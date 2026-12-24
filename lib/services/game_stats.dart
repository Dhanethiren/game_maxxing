import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import '../game/game_state.dart';
import 'player_profile.dart';

/// Where statistics go. The game only talks to [GameStats].
abstract class StatsSink {
  /// False when there is nowhere to send anything (web, tests, a build
  /// without Firebase settings): then the player is not asked either.
  Future<bool> open();

  /// Starts or stops sending. Stopping also forgets the install's random ID.
  Future<void> allow(bool on);

  Future<void> send(String name, Map<String, Object> facts);
  Future<void> crash(Object error, StackTrace? stack);

  static StatsSink create() {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    return mobile ? _FirebaseSink() : const NoStats();
  }
}

class NoStats implements StatsSink {
  const NoStats();
  @override
  Future<bool> open() async => false;
  @override
  Future<void> allow(bool on) async {}
  @override
  Future<void> send(String name, Map<String, Object> facts) async {}
  @override
  Future<void> crash(Object error, StackTrace? stack) async {}
}

/// Google Analytics for Firebase and Crashlytics. Both are switched off in the
/// app's manifest and only [allow] turns them on.
class _FirebaseSink implements StatsSink {
  @override
  Future<bool> open() async {
    try {
      await Firebase.initializeApp();
      return true;
    } catch (e) {
      debugPrint('No statistics: $e');
      return false;
    }
  }

  @override
  Future<void> allow(bool on) async {
    final analytics = FirebaseAnalytics.instance;
    final crashes = FirebaseCrashlytics.instance;
    // Never for advertising, whatever the player chose for ads.
    await analytics.setConsent(
      analyticsStorageConsentGranted: on,
      adStorageConsentGranted: false,
      adUserDataConsentGranted: false,
      adPersonalizationSignalsConsentGranted: false,
    );
    await analytics.setAnalyticsCollectionEnabled(on);
    await crashes.setCrashlyticsCollectionEnabled(on);
    if (!on) {
      await analytics.resetAnalyticsData();
      await crashes.deleteUnsentReports();
    }
  }

  @override
  Future<void> send(String name, Map<String, Object> facts) =>
      FirebaseAnalytics.instance.logEvent(name: name, parameters: facts);

  @override
  Future<void> crash(Object error, StackTrace? stack) =>
      FirebaseCrashlytics.instance.recordError(error, stack);
}

/// Simple facts about how the game is played, so that difficulty and ads can
/// be tuned on real numbers: docs/DATA.md lists every one of them.
///
/// * Nothing about who the player is, and nothing from outside the game.
/// * Where the law wants a yes first (Europe), nothing is sent before it.
///   Elsewhere the player can switch it off under Settings, Privacy.
/// * A problem here must never be felt in the game: every call returns at once
///   and swallows its own errors.
class GameStats {
  GameStats(this.profile, {StatsSink? sink}) : _sink = sink ?? const NoStats();

  final PlayerProfile profile;
  final StatsSink _sink;

  bool _open = false;

  /// Whether sending is allowed; null until that is known.
  bool? _allowed;

  /// What happened before it was known.
  final _early = <(String, Map<String, Object>)>[];
  static const _maxEarly = 60;

  /// There is somewhere to send to, so the player has something to decide.
  bool get available => _open;

  /// What the player has chosen, or the rule where they live.
  bool get wanted => profile.statsChoice ?? !(profile.statsMustAsk ?? true);

  /// Statistics are being sent.
  bool get on => _open && (_allowed ?? false);

  /// The player should be asked now: the law here wants a yes first.
  bool get shouldAsk =>
      _open && profile.statsChoice == null && (profile.statsMustAsk ?? false);

  /// Decides whether to send. [consentRegion] is Google's answer to "must
  /// this player be asked?", null if it could not say (e.g. offline).
  Future<void> start(Future<bool?> consentRegion) async {
    final answer = consentRegion.catchError((_) => null);
    try {
      _open = await _sink.open();
      if (!_open) return _early.clear();
      // An earlier answer counts at once; Google's may take a while.
      if (profile.statsChoice != null || profile.statsMustAsk != null) {
        await _apply();
      }
      final region = await answer;
      final known = region ?? profile.statsMustAsk;
      await profile.setStatsMustAsk(known ?? mayBeEurope());
      await _apply();
    } catch (e) {
      debugPrint('Statistics: $e');
    }
  }

  /// The player's own answer. It always wins.
  Future<void> choose(bool yes) async {
    await profile.setStatsChoice(yes);
    try {
      await _apply();
    } catch (e) {
      debugPrint('Statistics: $e');
    }
  }

  Future<void> _apply() async {
    if (!_open) return;
    final yes = wanted;
    // Not a no yet: keep the first facts in memory until the player answers.
    final waiting = !yes && profile.statsChoice == null;
    if (_allowed != yes) {
      _allowed = yes;
      await _sink.allow(yes);
    }
    if (waiting) return;
    final early = [..._early];
    _early.clear();
    if (!yes) return;
    for (final (name, facts) in early) {
      await _sink.send(name, facts);
    }
  }

  /// A careful guess for when Google can't say: anywhere near Europe counts,
  /// because asking once too often does no harm.
  static bool mayBeEurope({String? country, Duration? utcOffset}) {
    country ??= PlatformDispatcher.instance.locale.countryCode;
    utcOffset ??= DateTime.now().timeZoneOffset;
    const countries =
        'AT BE BG HR CY CZ DK EE FI FR DE GR HU IE IT LV LT LU MT NL PL PT RO '
        'SK SI ES SE IS LI NO GB CH';
    return countries.split(' ').contains(country) ||
        (utcOffset.inMinutes >= -60 && utcOffset.inMinutes <= 180);
  }

  void _log(String name, Map<String, Object> facts) {
    if (on) {
      unawaited(
        _sink
            .send(name, facts)
            .catchError((Object e) => debugPrint('Statistics: $e')),
      );
    } else if (_allowed == null || shouldAsk) {
      if (_early.length < _maxEarly) _early.add((name, facts));
    }
  }

  void crash(Object error, StackTrace? stack) {
    if (!on) return;
    unawaited(_sink.crash(error, stack).catchError((_) {}));
  }

  // ----------------------------------------------------------------- the game
  DateTime? _endedAt;
  String _adSince = 'none';

  static Map<String, Object> _about(GameState g) => {
    'mode': g.level == null ? 'classic' : 'journey',
    if (g.level != null) 'level': g.level!.number,
  };

  /// A game begins, or a saved one goes on ([saved]).
  void gameStart(GameState g, {required bool saved}) {
    final ended = _endedAt;
    _log('game_start', {
      ..._about(g),
      'saved': saved ? 1 : 0,
      'help': g.assist,
      'skill': (100 * g.skill).round(),
      'group': profile.testGroup,
      // Did the player go on, and did an ad come in between?
      if (ended != null) 'pause_s': DateTime.now().difference(ended).inSeconds,
      'ad_before': _adSince,
    });
    _endedAt = null;
    _adSince = 'none';
  }

  /// A game is over: [how] is `lost`, `won` (Journey) or `given_up`.
  void gameEnd(GameState g, String how, {int stars = 0}) {
    final best = g.bestBefore ?? 0;
    _log('game_end', {
      ..._about(g),
      'how': how,
      'score': g.score,
      'moves': g.movesMade,
      'seconds': g.played.inSeconds,
      'lines': g.linesClearedTotal,
      'best_combo': g.maxCombo,
      'most_lines': g.mostLines,
      'big_clears': g.bigClears,
      'perfect': g.perfectClears,
      'revived': g.revivesUsed,
      'help': g.assist,
      'group': profile.testGroup,
      if (g.level == null) ...{
        'skill': (100 * g.skill).round(),
        'challenge': (100 * g.challenge).round(),
        'best_before': best,
        'pct_of_best': best > 0 ? (100 * g.score / best).round() : 0,
        'new_best': g.score > best ? 1 : 0,
      } else ...{
        'pct_of_goal': (100 * g.goalProgress).round(),
        'stars': stars,
      },
    });
    _endedAt = DateTime.now();
    _adSince = 'none';
  }

  // --------------------------------------------------------------------- ads
  /// The player answered an offer. [pct] is how far the game had come (100 =
  /// the best score or the level's goal).
  void offerAnswered(
    String place,
    String style, {
    required bool yes,
    int? pct,
  }) => _log('offer_answer', {
    'place': place,
    'style': style,
    'yes': yes ? 1 : 0,
    'pct': ?pct,
  });

  /// An offer that could not be made: `no_ad` was loaded, or the player says
  /// no so often that it was left out (`rested`).
  void offerMissed(String place, String why) =>
      _log('offer_missed', {'place': place, 'why': why});

  /// The present after a losing streak: a revive without an ad.
  void freeRevive({required bool yes}) =>
      _log('free_revive', {'yes': yes ? 1 : 0});

  void rewardAd(String place, {required bool finished}) {
    _adSince = 'reward';
    _log('reward_ad', {'place': place, 'finished': finished ? 1 : 0});
  }

  void fullAd() {
    _adSince = 'full';
    _log('full_ad', {'games': profile.gamesPlayed});
  }

  // -------------------------------------------------------------------- rest
  void dailyReward(int day) => _log('daily_reward', {'day': day});
  void spin({required bool extra}) => _log('spin', {'extra': extra ? 1 : 0});
  void themeBought(String id) => _log('theme_bought', {'theme': id});
}
