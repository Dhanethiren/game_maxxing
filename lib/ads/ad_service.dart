import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

import '../services/phone.dart';

/// AdMob ad unit IDs.
///
/// These are Google's official TEST IDs and are safe to use while developing.
/// BEFORE PUBLISHING: create the app and two ad units (Rewarded and
/// Interstitial) in AdMob (https://apps.admob.com), replace the release IDs
/// below, and set the APPLICATION_ID in android/app/src/main/AndroidManifest.xml
/// and ios/Runner/Info.plist. Never click your own real ads.
class AdIds {
  static bool get _ios => defaultTargetPlatform == TargetPlatform.iOS;

  static const _testRewardedAndroid = 'ca-app-pub-3940256099942544/5224354917';
  static const _testRewardedIos = 'ca-app-pub-3940256099942544/1712485313';
  static const _testInterstitialAndroid =
      'ca-app-pub-3940256099942544/1033173712';
  static const _testInterstitialIos = 'ca-app-pub-3940256099942544/4411468910';

  // TODO(release): replace with your real ad unit IDs.
  static const _releaseRewardedAndroid = _testRewardedAndroid;
  static const _releaseRewardedIos = _testRewardedIos;
  static const _releaseInterstitialAndroid = _testInterstitialAndroid;
  static const _releaseInterstitialIos = _testInterstitialIos;

  static String get rewarded => kReleaseMode
      ? (_ios ? _releaseRewardedIos : _releaseRewardedAndroid)
      : (_ios ? _testRewardedIos : _testRewardedAndroid);

  static String get interstitial => kReleaseMode
      ? (_ios ? _releaseInterstitialIos : _releaseInterstitialAndroid)
      : (_ios ? _testInterstitialIos : _testInterstitialAndroid);
}

enum AdKind { reward, full }

/// Something worth knowing about an ad, for the statistics.
sealed class AdNews {
  const AdNews(this.kind);
  final AdKind kind;
}

/// Loading ended: [result] is `ok`, `no_fill` (nobody wanted to show one),
/// `network` (Google not reached) or `other`.
class AdLoad extends AdNews {
  const AdLoad(super.kind, this.result, this.seconds);
  final String result;
  final int seconds;

  /// AdMob's error codes differ between Android and iPhone.
  static String reason(int code, {required bool ios}) => code == 2
      ? 'network'
      : code == (ios ? 1 : 3)
      ? 'no_fill'
      : 'other';
}

/// What Google says one shown ad was worth to us.
class AdValue extends AdNews {
  const AdValue(super.kind, this.value, this.currency, this.precision);
  final double value;
  final String currency;
  final String precision;
}

/// Shows ads. The game only talks to this interface, so the ad network can be
/// swapped and tests can use [SimulatedAdService].
abstract class AdService {
  /// [age] is only known where the law makes the app store give it.
  Future<void> init({AgeGroup? age});

  /// Hears about loading and value of ads.
  set onNews(void Function(AdNews news)? listener);

  /// True when a rewarded ad is loaded and can be shown immediately.
  bool get isReady;

  /// Notifies when [isReady] may have changed. An ad needs a few seconds to
  /// load after the app starts, so offers listen and light up when it's there.
  Listenable get changes;

  bool get interstitialReady;

  /// Shows a rewarded ad. Completes with `true` only if the player earned the
  /// reward (watched to the end).
  Future<bool> showRewarded();

  /// Shows an interstitial if one is loaded. Completes when it's closed.
  Future<void> showInterstitial();

  /// True if the player must be offered a "Privacy options" button
  /// (required by Google for players in regions with consent laws).
  Future<bool> privacyOptionsRequired();

  Future<void> showPrivacyOptions();

  /// Whether the player is somewhere that wants consent first (Europe).
  /// Null if Google could not say. Answers once [init] is through.
  Future<bool?> consentRegion();

  static AdService create() {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return mobile ? AdMobService() : SimulatedAdService();
  }
}

class _Signal extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Load state of one cached full-screen ad. Google's guidance when you cache
/// ads yourself: replace them before they are an hour old, and limit retries
/// after failed loads instead of requesting again and again.
class _Cache<T extends AdWithoutView> {
  T? ad;
  DateTime? loadedAt;
  bool loading = false;
  int failures = 0;
  DateTime? lastAttempt;

  static const maxAge = Duration(minutes: 55);
  static const maxRetries = 6;

  /// The cached ad if it is still fresh; a stale one is thrown away.
  T? get fresh {
    final a = ad, at = loadedAt;
    if (a != null && (at == null || DateTime.now().difference(at) > maxAge)) {
      a.dispose();
      ad = null;
    }
    return ad;
  }

  T? take() {
    final a = fresh;
    ad = null;
    return a;
  }

  /// Whether a new load may start now: not already loading, nothing cached,
  /// and either under the retry limit or a while after the last attempt.
  bool get mayLoad {
    if (loading || fresh != null) return false;
    if (failures < maxRetries) return true;
    final last = lastAttempt;
    return last == null ||
        DateTime.now().difference(last) > const Duration(minutes: 2);
  }

  void onLoaded(T a) {
    ad = a;
    loadedAt = DateTime.now();
    loading = false;
    failures = 0;
  }

  /// Back off after a failure (2 s, 4 s ... 64 s) for up to [maxRetries]
  /// tries; after that, the next request for an ad tries again.
  void onFailed(void Function() retry) {
    loading = false;
    failures++;
    if (failures <= maxRetries) {
      Timer(Duration(seconds: 2 << (failures - 1).clamp(0, 5)), retry);
    }
  }
}

/// Real ads through Google AdMob, including the Google consent form (UMP),
/// which is required for players in the EU/UK.
class AdMobService implements AdService {
  final _rewarded = _Cache<RewardedAd>();
  final _interstitial = _Cache<InterstitialAd>();
  final _changes = _Signal();
  bool _canRequestAds = false;
  bool _started = false;

  @override
  void Function(AdNews news)? onNews;

  void _loaded(AdKind kind, _Cache<AdWithoutView> cache, String result) =>
      onNews?.call(
        AdLoad(
          kind,
          result,
          DateTime.now().difference(cache.lastAttempt!).inSeconds,
        ),
      );

  String _why(LoadAdError e) =>
      AdLoad.reason(e.code, ios: defaultTargetPlatform == TargetPlatform.iOS);

  void _paid(AdKind kind, double micros, PrecisionType p, String currency) =>
      onNews?.call(AdValue(kind, micros / 1e6, currency, p.name));

  @override
  Listenable get changes => _changes;

  /// Some ad networks report the reward just after the ad closes.
  static const _lateRewardGrace = Duration(milliseconds: 600);

  @override
  bool get isReady {
    if (_rewarded.fresh == null) _loadRewarded();
    return _rewarded.fresh != null;
  }

  @override
  bool get interstitialReady {
    if (_interstitial.fresh == null) _loadInterstitial();
    return _interstitial.fresh != null;
  }

  /// Ads must suit the rating of the game they are in, says Google Play, and a
  /// "teen" ad in a game for everyone is its first example of a violation. So
  /// the limit is "PG", what Google allows in family games too: no gambling and
  /// no alcohol. Young players get no ads chosen from what they do elsewhere,
  /// and a child under 13 only ads for general audiences.
  static RequestConfiguration careFor(AgeGroup? age) => RequestConfiguration(
    maxAdContentRating: age == AgeGroup.child
        ? MaxAdContentRating.g
        : MaxAdContentRating.pg,
    ageRestrictedTreatment: switch (age) {
      AgeGroup.child => AgeRestrictedTreatment.child,
      AgeGroup.teen => AgeRestrictedTreatment.teen,
      _ => AgeRestrictedTreatment.unspecified,
    },
  );

  @override
  Future<void> init({AgeGroup? age}) async {
    await MobileAds.instance.updateRequestConfiguration(careFor(age));
    // Consent from an earlier session: start loading ads straight away while
    // the consent status is refreshed (Google's recommended order).
    if (await ConsentInformation.instance.canRequestAds()) await _start();
    final done = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      // A child can't agree to anything here, so it isn't asked either.
      ConsentRequestParameters(tagForUnderAgeOfConsent: age == AgeGroup.child),
      () => ConsentForm.loadAndShowConsentFormIfRequired((_) {
        if (!done.isCompleted) done.complete();
      }),
      (_) {
        if (!done.isCompleted) done.complete();
      },
    );
    try {
      await done.future;
      _region.complete(switch (await ConsentInformation.instance
          .getConsentStatus()) {
        ConsentStatus.required || ConsentStatus.obtained => true,
        ConsentStatus.notRequired => false,
        ConsentStatus.unknown => null,
      });
    } catch (_) {
      if (!_region.isCompleted) _region.complete(null);
    }
    if (await ConsentInformation.instance.canRequestAds()) await _start();
  }

  final _region = Completer<bool?>();

  @override
  Future<bool?> consentRegion() => _region.future.timeout(
    const Duration(seconds: 60),
    onTimeout: () => null,
  );

  Future<void> _start() async {
    _canRequestAds = true;
    if (!_started) {
      _started = true;
      await MobileAds.instance.initialize();
    }
    _loadRewarded();
    _loadInterstitial();
  }

  void _loadRewarded() {
    if (!_canRequestAds || !_rewarded.mayLoad) return;
    _rewarded
      ..loading = true
      ..lastAttempt = DateTime.now();
    RewardedAd.load(
      adUnitId: AdIds.rewarded,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          _rewarded.onLoaded(ad);
          ad.onPaidEvent = (_, micros, precision, currency) =>
              _paid(AdKind.reward, micros, precision, currency);
          _loaded(AdKind.reward, _rewarded, 'ok');
          _changes.fire();
        },
        onAdFailedToLoad: (e) {
          _loaded(AdKind.reward, _rewarded, _why(e));
          _rewarded.onFailed(_loadRewarded);
        },
      ),
    );
  }

  void _loadInterstitial() {
    if (!_canRequestAds || !_interstitial.mayLoad) return;
    _interstitial
      ..loading = true
      ..lastAttempt = DateTime.now();
    InterstitialAd.load(
      adUnitId: AdIds.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial.onLoaded(ad);
          ad.onPaidEvent = (_, micros, precision, currency) =>
              _paid(AdKind.full, micros, precision, currency);
          _loaded(AdKind.full, _interstitial, 'ok');
        },
        onAdFailedToLoad: (e) {
          _loaded(AdKind.full, _interstitial, _why(e));
          _interstitial.onFailed(_loadInterstitial);
        },
      ),
    );
  }

  @override
  Future<bool> privacyOptionsRequired() async =>
      await ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
      PrivacyOptionsRequirementStatus.required;

  @override
  Future<void> showPrivacyOptions() async {
    final done = Completer<void>();
    await ConsentForm.showPrivacyOptionsForm((_) {
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    if (await ConsentInformation.instance.canRequestAds()) {
      await _start();
    } else {
      _canRequestAds = false;
    }
  }

  @override
  Future<bool> showRewarded() async {
    final ad = _rewarded.take();
    _changes.fire();
    if (ad == null) {
      _loadRewarded();
      return false;
    }
    final result = Completer<bool>();
    var earned = false;
    void finish(bool value) {
      if (!result.isCompleted) result.complete(value);
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        if (earned) {
          finish(true);
        } else {
          Timer(_lateRewardGrace, () => finish(earned));
        }
        _loadRewarded();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        finish(false);
        _loadRewarded();
      },
    );
    try {
      await ad.show(onUserEarnedReward: (_, _) => earned = true);
    } catch (e) {
      // Never leave the game waiting on an ad that could not open.
      debugPrint('Rewarded ad failed to show: $e');
      ad.dispose();
      finish(false);
      _loadRewarded();
    }
    return result.future;
  }

  @override
  Future<void> showInterstitial() async {
    final ad = _interstitial.take();
    if (ad == null) {
      _loadInterstitial();
      return;
    }
    final closed = Completer<void>();
    void finish() {
      if (!closed.isCompleted) closed.complete();
    }

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        finish();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        finish();
        _loadInterstitial();
      },
    );
    try {
      await ad.show();
    } catch (e) {
      debugPrint('Interstitial failed to show: $e');
      ad.dispose();
      finish();
      _loadInterstitial();
    }
    return closed.future;
  }
}

/// Stand-in used on web/desktop and in tests: waits briefly and grants the
/// reward, so every ad flow can be tried without a phone.
class SimulatedAdService implements AdService {
  SimulatedAdService({this.delay = const Duration(milliseconds: 1200)});

  final Duration delay;
  int rewardedShown = 0;
  int interstitialsShown = 0;

  /// Whether the player watches to the end.
  bool earns = true;

  @override
  void Function(AdNews news)? onNews;

  /// What [consentRegion] answers.
  bool? region = false;

  final _ready = ValueNotifier(true);
  set ready(bool value) => _ready.value = value;

  @override
  Listenable get changes => _ready;

  @override
  bool get isReady => _ready.value;

  @override
  bool get interstitialReady => true;

  @override
  Future<void> init({AgeGroup? age}) async {}

  @override
  Future<bool> privacyOptionsRequired() async => false;

  @override
  Future<void> showPrivacyOptions() async {}

  @override
  Future<bool?> consentRegion() async => region;

  @override
  Future<bool> showRewarded() async {
    rewardedShown++;
    await Future<void>.delayed(delay);
    return earns;
  }

  @override
  Future<void> showInterstitial() async {
    interstitialsShown++;
    await Future<void>.delayed(delay);
  }
}
