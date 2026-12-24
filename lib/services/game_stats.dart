import 'dart:async';
import 'dart:math';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';

import '../ads/ad_service.dart';
import '../game/game_record.dart';
import '../game/game_state.dart';
import '../game/piece.dart';
import 'connection.dart';
import 'play_log.dart';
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

  /// Puts this installation into broad groups (at most 25 names).
  Future<void> describe(String group, String value);

  /// The values set in the console for this installation (see Rules). Fails
  /// while there is no connection.
  Future<Map<String, String>> tests();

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
  @override
  Future<void> describe(String group, String value) async {}
  @override
  Future<Map<String, String>> tests() async => const {};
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

  @override
  Future<void> describe(String group, String value) =>
      FirebaseAnalytics.instance.setUserProperty(name: group, value: value);

  /// Firebase draws who takes part in a test, and remembers it.
  @override
  Future<Map<String, String>> tests() async {
    final config = FirebaseRemoteConfig.instance;
    await config.setConfigSettings(
      RemoteConfigSettings(
        fetchTimeout: const Duration(seconds: 20),
        // Often enough to end a bad test the same day.
        minimumFetchInterval: const Duration(hours: 6),
      ),
    );
    await config.fetchAndActivate();
    return {for (final e in config.getAll().entries) e.key: e.value.asString()};
  }
}

/// Simple facts about how the game is played, so that difficulty and ads can
/// be tuned on real numbers: docs/DATA.md lists every one of them.
///
/// * Nothing about who the player is, and nothing from outside the game.
/// * Nothing is sent, or even noted, before the terms are accepted.
/// * Accepting the terms covers it, except where the player must have a say
///   of their own: see [optional].
/// * Nothing at all about children under 13 (see [Phone.ageGroup]).
/// * A problem here must never be felt in the game: every call returns at once
///   and swallows its own errors.
class GameStats {
  GameStats(
    this.profile, {
    StatsSink? sink,
    Connection? connection,
    DateTime Function()? now,
  }) : _sink = sink ?? const NoStats(),
       _connection = connection ?? Connection(),
       _now = now ?? DateTime.now {
    _lastNet = _connection.value;
    _connection.addListener(_onConnection);
  }

  final PlayerProfile profile;
  final StatsSink _sink;
  final Connection _connection;
  final DateTime Function() _now;

  bool _open = false;

  /// Whether sending is allowed; null until that is known.
  bool? _allowed;

  /// What happened before it was known.
  final _early = <(String, Map<String, Object>)>[];
  static const _maxEarly = 150;

  /// There is somewhere to send to, so the player has something to decide.
  bool get available => _open;

  /// What the player has chosen, or the rule where they live.
  bool get wanted => profile.statsChoice ?? !(profile.statsMustAsk ?? true);

  /// Statistics are being sent.
  bool get on => _open && (_allowed ?? false);

  /// The law here wants a yes first. Accepting the terms is not enough: a yes
  /// to statistics must be free, so it can't be the price for playing.
  bool get mustAsk => profile.statsMustAsk ?? false;

  /// The player can switch the statistics off and on again. That is so where
  /// they were asked, because taking a yes back must be as easy as giving it
  /// (Europe), and on every iPhone (Apple's rules). Everywhere else accepting
  /// the terms is the yes, and there is no switch.
  bool get optional =>
      mustAsk ||
      profile.statsChoice != null ||
      defaultTargetPlatform == TargetPlatform.iOS;

  /// The player should be asked now.
  bool get shouldAsk => _open && profile.statsChoice == null && mustAsk;

  /// Decides whether to send. [consentRegion] is Google's answer to "must
  /// this player be asked?", null if it could not say (e.g. offline).
  Future<void> start(Future<bool?> consentRegion) async {
    final answer = consentRegion.catchError((_) => null);
    try {
      _open = await _sink.open();
      if (!_open) return _early.clear();
      unawaited(_connection.watch());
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

  /// The player declines the terms. Whoever had accepted older ones is no
  /// longer counted from now on; for everybody else nothing ever started.
  Future<void> termsDeclined() async {
    if (!profile.termsAcceptedBefore) return;
    await stop();
    _allowed = null; // decided anew if they come back and accept
  }

  /// Nothing is counted from now on.
  Future<void> stop() async {
    _allowed = false;
    try {
      if (_open || await _sink.open()) await _sink.allow(false);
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
      // A no counts at once, a yes only when sending really is switched on.
      if (!yes) _allowed = false;
      await _sink.allow(yes);
      _allowed = yes;
    }
    if (waiting) return;
    final early = [..._early];
    _early.clear();
    if (!yes) {
      _described.clear();
      await profile.setRules(null);
      return profile.savePlayLog(null);
    }
    _describe();
    for (final (name, facts) in early) {
      await _sink.send(name, facts);
    }
    _report();
    unawaited(_askForTests());
  }

  /// Which changes this player tries out. Only for those who are counted:
  /// nobody else's reaction could be seen, so they play the usual game.
  Future<void> _askForTests() async {
    if (!on) return;
    try {
      final values = await _sink.tests();
      if (!on) return; // switched off in the meantime
      await profile.setRules(values);
      _describe();
    } catch (e) {
      // No connection: the last answer stays.
      debugPrint('Tests: $e');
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
    if (!profile.termsAccepted) return;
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

  // ------------------------------------------------------- online or offline
  /// Null while that is not known.
  bool? get online => _connection.online;

  String get _net => _connection.value?.name ?? 'unknown';

  /// What the connection was during this game.
  final _during = <bool>{};

  /// True or false for a whole game, null if it changed on the way.
  bool? get _onlineAllGame =>
      _during.length > 1 ? null : _during.firstOrNull ?? true;

  Net? _lastNet;

  void _onConnection() {
    final now = _connection.value, before = _lastNet;
    if (now == before || now == null) return;
    _lastNet = now;
    if (_playing) _during.add(now != Net.none);
    // Leaving or finding the internet while the game is open. Changes of
    // network (Wi-Fi to mobile) don't matter.
    if (before != null && (before == Net.none) != (now == Net.none)) {
      _log('net_change', {
        'online': now == Net.none ? 0 : 1,
        'where': _where,
        ..._lastAdFacts,
      });
    }
    _report();
  }

  /// Sends the summary of earlier days once the phone is online.
  void _report() {
    if (!on || _connection.online != true) return;
    final log = PlayLog.load(profile.playLog), today = _today;
    if (!log.due(today)) return;
    _log('play_report', {
      ...log.report(today),
      'habit': log.habit,
      'coins': profile.coins,
      'best': profile.bestScore,
      'player_level': profile.level,
      'journey_level': profile.journeyLevel,
      'streak': profile.dailyStreak,
    });
    log.sent();
    unawaited(profile.savePlayLog(log.save()));
  }

  /// Days are counted on the player's own calendar.
  int get _today {
    final t = _now();
    return DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  }

  // ------------------------------------------------------------------ groups
  final _described = <String, String>{};

  static String _bucket(int n) => n == 0
      ? '0'
      : n < 5
      ? '1-4'
      : n < 20
      ? '5-19'
      : n < 100
      ? '20-99'
      : '100+';

  /// Google drops longer texts.
  static String _cut(String text, int most) =>
      text.length <= most ? text : text.substring(0, most);

  /// Broad groups, to compare players with each other in the reports.
  void _describe() {
    if (!on) return;
    final p = profile;
    final groups = {
      'net_habit': PlayLog.load(p.playLog).habit,
      'games_played': _bucket(p.gamesPlayed),
      'ads_watched': _bucket(p.adsWatched),
      'player_skill': p.gamesPlayed < 3
          ? 'new'
          : p.skill < 0.33
          ? 'low'
          : (p.skill < 0.75 ? 'middle' : 'high'),
      'test_group': _cut(p.rules.label, 36),
      'theme': p.selectedTheme,
      'sound': p.soundOn ? 'on' : 'off',
      'music': p.musicOn ? 'on' : 'off',
      'vibration': p.hapticsOn ? 'on' : 'off',
    };
    for (final MapEntry(:key, :value) in groups.entries) {
      if (_described[key] == value) continue;
      _described[key] = value;
      unawaited(
        _sink
            .describe(key, value)
            .catchError((Object e) => debugPrint('Statistics: $e')),
      );
    }
  }

  // ---------------------------------------------------------------- the visit
  String _screen = 'home';
  bool _playing = false;

  /// The screen in front, or `result` while a finished game shows its result.
  String get _where => _screen == 'game' && !_playing ? 'result' : _screen;

  /// [name] is in front, freshly [opened] or because something closed.
  void screen(String name, {required bool opened}) {
    _screen = name;
    if (opened && name != 'game') _log('screen', {'name': name});
  }

  DateTime? _leftAt;

  /// The app went to the background. An ad on top doesn't count.
  void leave() {
    if (_adOpenedAt != null) return;
    _leftAt = _now();
    _log('app_left', {
      'where': _where,
      'visit_s': _now().difference(profile.sessionStart).inSeconds,
      'visit_games': profile.gamesThisSession,
      'net': _net,
      ..._lastAdFacts,
    });
    _describe();
  }

  void back() {
    // Switching on failed earlier: try again.
    if (_open && wanted && _allowed != true) {
      unawaited(
        _apply().catchError((Object e) => debugPrint('Statistics: $e')),
      );
    }
    final left = _leftAt;
    if (left == null) return;
    _leftAt = null;
    _log('app_back', {
      'where': _where,
      'away_s': _now().difference(left).inSeconds,
      'net': _net,
    });
    _report();
    unawaited(_askForTests());
  }

  // -------------------------------------------------------------- smoothness
  int _frames = 0, _slow = 0;

  /// Frames drawn, each with the time its slower half took.
  void frames(Iterable<Duration> times) {
    if (!_playing || _screen != 'game') return;
    for (final t in times) {
      _frames++;
      if (t.inMicroseconds > 16700) _slow++;
    }
  }

  // ----------------------------------------------------------------- the game
  DateTime? _endedAt;
  String _adSince = 'none';

  static Map<String, Object> _about(GameState g) => {
    'mode': g.level == null ? 'classic' : 'journey',
    if (g.level != null) 'level': g.level!.number,
    'test': _cut(g.rules.label, 100),
  };

  /// A game begins, or a saved one goes on ([saved]).
  void gameStart(GameState g, {required bool saved}) {
    final ended = _endedAt;
    _playing = true;
    _during.clear();
    if (_connection.online case final online?) _during.add(online);
    _frames = _slow = 0;
    _log('game_start', {
      ..._about(g),
      'saved': saved ? 1 : 0,
      'help': g.assist,
      'skill': (100 * g.skill).round(),
      // Did the player go on, and did an ad come in between?
      if (ended != null) 'pause_s': _now().difference(ended).inSeconds,
      'ad_before': _adSince,
      'net': _net,
      'visit_games': profile.gamesThisSession,
      'games': profile.gamesPlayed,
      'day': _now().difference(profile.firstOpenAt).inDays,
    });
    _endedAt = null;
    _adSince = 'none';
  }

  /// A game is over: [how] is `lost`, `won` (Journey) or `given_up`.
  void gameEnd(GameState g, String how, {int stars = 0}) {
    final best = g.bestBefore ?? 0;
    final online = _onlineAllGame;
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
      'fill': (100 * g.board.fillRatio).round(),
      if (how == 'lost') 'stuck': stuck(g.tray),
      'online': switch (online) {
        true => 'yes',
        false => 'no',
        null => 'partly',
      },
      // Drops where the piece did not fit, and choppy pictures.
      'misses': g.misses,
      if (_frames > 60) 'slow_pct': (100 * _slow / _frames).round(),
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
    _sendBlocks(g, how);
    _endedAt = _now();
    _adSince = 'none';
    _playing = false;
    if (on) {
      final log = PlayLog.load(profile.playLog)
        ..add(online: online, seconds: g.played.inSeconds, day: _today);
      unawaited(profile.savePlayLog(log.save()));
    }
    _describe();
  }

  /// The kinds of the blocks that no longer fitted, small ones first.
  static String stuck(Iterable<Piece?> hand) {
    final shapes = [
      for (final p in hand)
        if (p != null) shapeOf(p),
    ]..sort();
    return {for (final i in shapes) i < 0 ? 'other' : kKinds[i].id}.join(' + ');
  }

  /// Letters in one field (Google takes 100) and fields in one event.
  static const blockField = 33 * GameRecord.entry, blockFields = 16;

  /// The whole game, block by block (see GameRecord).
  void _sendBlocks(GameState g, String how) {
    final record = g.record;
    if (record == null || g.movesMade == 0) return;
    const most = blockField * blockFields;
    for (var part = 0; part * most < record.length; part++) {
      final text = record.substring(part * most);
      _log('game_blocks', {
        ..._about(g),
        'how': how,
        'score': g.score,
        'skill': (100 * g.skill).round(),
        'help': g.assist,
        'part': part + 1,
        for (var i = 0; i < blockFields && i * blockField < text.length; i++)
          'b${'${i + 1}'.padLeft(2, '0')}': text.substring(
            i * blockField,
            min((i + 1) * blockField, text.length),
          ),
      });
    }
  }

  /// The very first block was placed, [after] the game began.
  void firstMove(Duration after) =>
      _log('first_move', {'seconds': after.inSeconds});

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

  String _adPlace = '';
  DateTime? _adOpenedAt, _adClosedAt;

  /// How long ago the last ad was and what it was, if there was one.
  Map<String, Object> get _lastAdFacts => {
    if (_adClosedAt case final at?) ...{
      'last_ad': _lastAd,
      'ad_ago_s': _now().difference(at).inSeconds,
    },
  };
  String _lastAd = 'none';

  /// An ad is about to open at [place].
  void adOpens(String place) {
    _adPlace = place;
    _adOpenedAt = _now();
  }

  int _adClosed(String kind) {
    final opened = _adOpenedAt, now = _now();
    _adOpenedAt = null;
    _adClosedAt = now;
    _adSince = _lastAd = kind;
    return opened == null ? 0 : now.difference(opened).inSeconds;
  }

  void rewardAd(String place, {required bool finished}) => _log('reward_ad', {
    'place': place,
    'finished': finished ? 1 : 0,
    'seconds': _adClosed('reward'),
    'net': _net,
  });

  void fullAd() => _log('full_ad', {
    'seconds': _adClosed('full'),
    'games': profile.gamesPlayed,
  });

  final _loads = <AdKind, String>{};

  /// What the ad network reports.
  void adNews(AdNews news) {
    switch (news) {
      case AdLoad(:final kind, :final result, :final seconds):
        // Retries repeat themselves: only a change is news. `network` while
        // the phone is online usually means a blocked or very poor connection.
        final now = '$result ${_connection.online}';
        if (_loads[kind] == now) return;
        _loads[kind] = now;
        _log('ad_load', {
          'kind': kind.name,
          'result': result,
          'net': _net,
          'seconds': seconds,
        });
      case AdValue():
        _log('ad_value', {
          'kind': news.kind.name,
          'place': _adPlace,
          'value': news.value,
          'currency': news.currency,
          'precision': news.precision,
        });
    }
  }

  // -------------------------------------------------------------------- rest
  void termsAccepted(Duration after) => _log('terms_accepted', {
    'version': PlayerProfile.termsVersion,
    'seconds': after.inSeconds,
  });
  void dailyReward(int day) => _log('daily_reward', {'day': day});
  void spin({required bool extra}) => _log('spin', {'extra': extra ? 1 : 0});
  void themeBought(String id) =>
      _log('theme_bought', {'theme': id, 'coins_left': profile.coins});
  void themeUsed(String id) {
    _log('theme_used', {'theme': id});
    _describe();
  }

  /// Sound, music or vibration was switched.
  void setting(String name, {required bool on}) {
    _log('setting', {'name': name, 'on': on ? 1 : 0});
    _describe();
  }

  /// Saving progress online: the player is `ready` (signed in by Google),
  /// was `asked`, answered `yes` or `no`, it `failed`, or progress from another
  /// phone was `loaded`.
  void cloud(String step) => _log('cloud', {'step': step});
  void goalDone(String goal) => _log('goal_done', {'goal': goal});
  void achievement(String id) => _log('achievement', {'id': id});
  void levelUp(int level) => _log('player_level_up', {'reached': level});
  void ratingAsked() => _log('rating_asked', {'games': profile.gamesPlayed});
  void storeOpened() => _log('store_opened', {'games': profile.gamesPlayed});
}
