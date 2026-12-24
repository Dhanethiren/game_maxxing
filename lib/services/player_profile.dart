import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/dealer.dart';
import '../game/rules.dart';
import 'achievements.dart';
import 'phone.dart';
import 'progression.dart';

/// Minimal key-value storage used by [PlayerProfile].
abstract class KeyValueStore {
  Object? get(String key);
  Future<void> set(String key, Object value);
  Future<void> remove(String key);
}

class _PrefsStore implements KeyValueStore {
  _PrefsStore(this._p);
  final SharedPreferences _p;

  @override
  Object? get(String key) => _p.get(key);

  @override
  Future<void> set(String key, Object value) => _safely(
    () => switch (value) {
      int v => _p.setInt(key, v),
      bool v => _p.setBool(key, v),
      String v => _p.setString(key, v),
      _ => throw ArgumentError('Unsupported type for $key'),
    },
  );

  @override
  Future<void> remove(String key) => _safely(() => _p.remove(key));

  /// A failed write (e.g. the phone's storage is full) must not freeze the
  /// game: the value stays in memory and the next write tries again.
  static Future<void> _safely(Future<bool> Function() write) async {
    try {
      await write();
    } catch (e) {
      debugPrint('Could not save: $e');
    }
  }
}

/// Fallback when device storage is unavailable (and for tests): works, but
/// forgets everything when the app closes.
class MemoryStore implements KeyValueStore {
  MemoryStore([Map<String, Object>? initial]) : _data = {...?initial};
  final Map<String, Object> _data;

  @override
  Object? get(String key) => _data[key];

  @override
  Future<void> set(String key, Object value) async => _data[key] = value;

  @override
  Future<void> remove(String key) async => _data.remove(key);
}

/// Everything the game remembers about the player, all stored on the device.
class PlayerProfile extends ChangeNotifier {
  PlayerProfile(this._store);

  static Future<PlayerProfile> load() async =>
      PlayerProfile(_PrefsStore(await SharedPreferences.getInstance()));

  final KeyValueStore _store;

  int _int(String k, [int d = 0]) => _store.get(k) as int? ?? d;
  bool _bool(String k, [bool d = false]) => _store.get(k) as bool? ?? d;
  String? _str(String k) => _store.get(k) as String?;

  Future<void> _set(String k, Object v) async {
    await _store.set(k, v);
    notifyListeners();
  }

  // ------------------------------------------------------- session counters
  int gamesThisSession = 0;
  int adsWatchedThisSession = 0;
  int interstitialsThisSession = 0;
  DateTime sessionStart = DateTime.now();

  /// Away longer than this and coming back counts as a new visit.
  static const sessionTimeout = Duration(minutes: 30);
  DateTime? _leftAt;

  /// The app went to the background.
  void onLeave([DateTime? now]) => _leftAt = now ?? DateTime.now();

  /// The app came back. Phones keep apps in memory for days, so without this
  /// a "session" would never end: the ad limits would never reset and the
  /// daily reward would not be offered again. Returns true for a new session.
  bool onReturn([DateTime? now]) {
    final t = now ?? DateTime.now(), left = _leftAt;
    _leftAt = null;
    if (left == null || t.difference(left) < sessionTimeout) return false;
    sessionStart = t;
    gamesThisSession = 0;
    adsWatchedThisSession = 0;
    interstitialsThisSession = 0;
    notifyListeners();
    return true;
  }

  // ------------------------------------------------------------------ stats
  int get bestScore => _int('bestScore');
  int get gamesPlayed => _int('gamesPlayed');

  /// Returns true if [score] is a new best.
  Future<bool> submitScore(int score) async {
    if (score <= bestScore) return false;
    await _set('bestScore', score);
    return true;
  }

  /// Ends a Classic game the player gives up (Restart, or New game over a
  /// saved one). Nothing earned is lost: best score, coins and XP are kept.
  Future<void> bankAbandonedGame({required int score, int lines = 0}) async {
    await submitScore(score);
    await clearSavedGame();
    final coins = Progression.coinsForAbandoned(score, lines);
    if (coins > 0) await addCoins(coins);
    if (score > 0) await addXp(score);
  }

  Future<void> onGameStarted() async => gamesThisSession++;

  /// [played] counts towards the time on the saved progress (CloudSave).
  Future<void> onGameFinished([Duration played = Duration.zero]) async {
    await _store.set('playedSeconds', _int('playedSeconds') + played.inSeconds);
    await _set('gamesPlayed', gamesPlayed + 1);
    await _set('gamesSinceInterstitial', gamesSinceInterstitial + 1);
  }

  // -------------------------------------------------------------------- ads
  DateTime? _time(String k) {
    final ms = _store.get(k) as int?;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  DateTime? get lastAdAt => _time('lastAdAt');
  DateTime? get lastInterstitialAt => _time('lastInterstitialAt');
  int get gamesSinceInterstitial => _int('gamesSinceInterstitial');

  /// Saved state of the offer pacing (see RewardOffers).
  String? get pacing => _str('pc');

  /// Saved quietly: it changes nothing on screen.
  Future<void> savePacing(String state) => _store.set('pc', state);

  /// Removes offer data written by older versions of the game.
  Future<void> forgetLegacyOfferData() async {
    for (final k in const [
      'offerOptimizer',
      'lifetimeOffers',
      'lifetimeAccepts',
      'testGroup',
    ]) {
      if (_store.get(k) != null) await _store.remove(k);
    }
  }

  /// Rewarded ads watched since the installation.
  int get adsWatched => _int('adsWatched');

  Future<void> onAdWatched() async {
    adsWatchedThisSession++;
    await _store.set('adsWatched', adsWatched + 1);
    await _set('lastAdAt', DateTime.now().millisecondsSinceEpoch);
  }

  Future<void> onInterstitialShown() async {
    interstitialsThisSession++;
    await _set('lastInterstitialAt', DateTime.now().millisecondsSinceEpoch);
    await _set('gamesSinceInterstitial', 0);
  }

  // ------------------------------------------------------- coins and levels
  int get coins => _int('coins');
  int get xp => _int('xp');
  int get level => Progression.levelForXp(xp);

  Future<void> addCoins(int amount) => _set('coins', coins + amount);

  Future<bool> spendCoins(int amount) async {
    if (coins < amount) return false;
    await _set('coins', coins - amount);
    return true;
  }

  /// Adds XP and pays level-up rewards. Returns the levels reached (if any).
  Future<List<int>> addXp(int amount) async {
    final before = level;
    await _set('xp', xp + amount);
    final reached = [for (var l = before + 1; l <= level; l++) l];
    for (final l in reached) {
      await addCoins(Progression.levelUpReward(l));
    }
    return reached;
  }

  // ---------------------------------------------------------------- settings
  bool get soundOn => _bool('soundOn', true);
  bool get musicOn => _bool('musicOn', true);
  bool get hapticsOn => _bool('hapticsOn', true);
  bool get tutorialDone => _bool('tutorialDone');

  Future<void> setSoundOn(bool v) => _set('soundOn', v);
  Future<void> setMusicOn(bool v) => _set('musicOn', v);
  Future<void> setHapticsOn(bool v) => _set('hapticsOn', v);
  Future<void> setTutorialDone() => _set('tutorialDone', true);

  // ------------------------------------------------------------------- terms
  /// Raise this when TERMS.md or PRIVACY.md change in a way that matters to
  /// players: everyone is then asked to accept again.
  static const termsVersion = 4;

  /// Without this there is no game, no ad and no statistics.
  bool get termsAccepted => _int('terms') >= termsVersion;

  /// These terms or older ones.
  bool get termsAcceptedBefore => _int('terms') > 0;
  Future<void> acceptTerms() => _set('terms', termsVersion);

  // -------------------------------------------------------------- statistics
  /// The player's own answer to sending game statistics; null = was never
  /// asked, because accepting the terms covers it (see GameStats.optional).
  bool? get statsChoice => _store.get('statsAnswer') as bool?;
  Future<void> setStatsChoice(bool v) => _set('statsAnswer', v);

  /// Whether this player must be asked first; null = not known yet.
  bool? get statsMustAsk => _store.get('statsMustAsk') as bool?;
  Future<void> setStatsMustAsk(bool v) => _store.set('statsMustAsk', v);

  /// What the app store says about the player's age, where it has to
  /// ([Phone.ageGroup]). Stays on this phone.
  AgeGroup? get ageGroup => AgeGroup.values.asNameMap()[_str('ageGroup')];
  Future<void> setAgeGroup(AgeGroup? group) => group == null
      ? _store.remove('ageGroup')
      : _store.set('ageGroup', group.name);

  /// Games with and without internet (see PlayLog). Null forgets them.
  String? get playLog => _str('playLog');
  Future<void> savePlayLog(String? log) =>
      log == null ? _store.remove('playLog') : _store.set('playLog', log);

  // --------------------------------------------------- progress saved online
  /// What CloudSave needs to remember on this phone.
  String? get cloudMemory => _str('cloud');
  void saveCloudMemory(String json) => unawaited(_store.set('cloud', json));

  /// How often the player was reminded to save the progress.
  int get cloudReminders => _int('cloudReminders');
  Future<void> addCloudReminder() =>
      _store.set('cloudReminders', cloudReminders + 1);

  /// Raw values for CloudSave.
  Object? read(String key) => _store.get(key);

  /// Takes over [values] (null removes) in one step: everything else in the
  /// game sees all of them or none.
  void restore(Map<String, Object?> values) {
    var changed = false;
    for (final MapEntry(:key, :value) in values.entries) {
      if (_store.get(key) == value) continue;
      changed = true;
      unawaited(value == null ? _store.remove(key) : _store.set(key, value));
    }
    if (changed) notifyListeners();
  }

  // ------------------------------------------------------------------ themes
  String get selectedTheme => _str('theme') ?? 'dawn';

  Set<String> get ownedThemes => {
    // The free themes (price 0 in GameTheme.all).
    'dawn',
    'ocean',
    'night',
    ...?_str('ownedThemes')?.split(','),
  };

  Future<void> selectTheme(String id) => _set('theme', id);

  Future<bool> buyTheme(String id, int price) async {
    if (ownedThemes.contains(id)) return true;
    if (!await spendCoins(price)) return false;
    await _set('ownedThemes', {...ownedThemes, id}.join(','));
    return true;
  }

  // ----------------------------------------------------------- daily reward
  int? get lastDailyClaimDay => _store.get('dailyDay') as int?;
  int get dailyStreak => _int('dailyStreak');

  /// Streak day (1-7) that can be claimed now, or null if already claimed.
  int? claimableDailyDay([DateTime? now]) => Progression.claimableStreakDay(
    lastClaimDay: lastDailyClaimDay,
    streak: dailyStreak,
    now: now ?? DateTime.now(),
  );

  /// Claims today's reward ([multiplier] 2 after watching an ad). Returns coins.
  Future<int> claimDaily({int multiplier = 1, DateTime? now}) async {
    final day = claimableDailyDay(now);
    if (day == null) return 0;
    final coins = Progression.dailyRewards[day - 1] * multiplier;
    await _set('dailyDay', Progression.dayKey(now ?? DateTime.now()));
    await _set('dailyStreak', day);
    await addCoins(coins);
    return coins;
  }

  // ------------------------------------------------------------------ journey
  /// Highest level the player may play (levels below it are completed).
  int get journeyLevel => _int('journeyLevel', 1);
  int get journeyWinStreak => _int('journeyStreak');

  Map<int, int> get journeyStars {
    final s = _str('journeyStars');
    if (s == null) return {};
    try {
      return {
        for (final e in (jsonDecode(s) as Map<String, dynamic>).entries)
          int.parse(e.key): e.value as int,
      };
    } catch (_) {
      return {};
    }
  }

  /// Records a completed level and pays coins. Returns the coins earned.
  Future<int> completeLevel(int level, int stars) async {
    final firstTime = level >= journeyLevel;
    final streak = journeyWinStreak;
    final coins = firstTime
        ? Progression.levelCoins(level, stars, streak)
        : Progression.replayCoins;
    final all = journeyStars;
    all[level] = max(all[level] ?? 0, stars);
    await _set(
      'journeyStars',
      jsonEncode({for (final e in all.entries) '${e.key}': e.value}),
    );
    if (firstTime) {
      await _set('journeyLevel', level + 1);
      await _set('journeyStreak', streak + 1);
    }
    await addCoins(coins);
    return coins;
  }

  /// A lost level ends the win streak, unless it was a replay of a level
  /// already completed (replays neither raise nor reset the streak).
  Future<void> failLevel([int? level]) async {
    if (level != null && level < journeyLevel) return;
    await _set('journeyStreak', 0);
  }

  // ------------------------------------------------------ gentle assistance
  /// The score this player's Classic games usually end with: a running
  /// average in which the last few games count most. Until there is one, half
  /// the best score.
  int get usualScore => _int('usualScore', bestScore ~/ 2);

  /// 0 (new) to 1 (strong), see [Dealer.challenge].
  double get skill => Dealer.skillFor(usualScore);

  /// Classic games in a row that ended well under the player's usual score.
  /// (Not the best: after one lucky game nearly every game is far below it.)
  int get poorGames => _int('poorGames');

  /// 0-2: how much the dealer should help in the next Classic game. A run of
  /// poor games is when players are most likely to quit, so the next deals
  /// lean a little kinder (engagement-based difficulty adjustment: up to 9%
  /// more engagement in Electronic Arts games, Xue et al., WWW 2017).
  int get assistLevel => min(poorGames ~/ 2, 2);

  /// Call before the best score is updated.
  Future<void> recordClassicResult(int score) async {
    final usual = max(usualScore, 150);
    final poor = usual >= 200 && score < usual * 0.5;
    await _set('poorGames', poor ? poorGames + 1 : 0);
    await _set('usualScore', (usual * 0.8 + score * 0.2).round());
  }

  /// A revive without an ad: after a few poor games in a row, once a day.
  bool freeReviveDue([DateTime? now]) =>
      poorGames >= rules[Knob.giftAfter] &&
      _store.get('freeReviveDay') != Progression.dayKey(now ?? DateTime.now());

  Future<void> useFreeRevive([DateTime? now]) =>
      _set('freeReviveDay', Progression.dayKey(now ?? DateTime.now()));

  // ------------------------------------------------------------------- tests
  /// The numbers this player's next games are played with: nearly always the
  /// usual ones. A small group tries out a change (docs/EXPERIMENTS.md).
  Rules get rules => _rules ??= Rules.read(_json('rules'));
  Rules? _rules;

  /// What the Firebase console says for this player; null takes them out of
  /// every test. Counts from the next game on, never in the middle of one.
  Future<void> setRules(Map<String, Object?>? values) async {
    final next = Rules.read(values);
    if (next.label == rules.label) return;
    _rules = next;
    await (next == Rules.usual
        ? _store.remove('rules')
        : _store.set('rules', jsonEncode(next.toJson())));
  }

  // ----------------------------------------------------------- daily spin
  bool get freeSpinAvailable =>
      _store.get('spinDay') != Progression.dayKey(DateTime.now());

  bool get extraSpinAvailable =>
      !freeSpinAvailable &&
      _store.get('extraSpinDay') != Progression.dayKey(DateTime.now());

  /// Uses up a spin and books its prize straight away, so leaving while the
  /// wheel still turns can't lose it. The screen hears of it only when the
  /// wheel has stopped ([announceSpin]): the coin counter must not give the
  /// result away.
  Future<void> useSpin({required bool extra, required int prize}) async {
    await _store.set(
      extra ? 'extraSpinDay' : 'spinDay',
      Progression.dayKey(DateTime.now()),
    );
    await _store.set('coins', coins + prize);
  }

  void announceSpin() => notifyListeners();

  // ------------------------------------------------------------- achievements
  Set<String> get unlockedAchievements => {
    ...?_str('achievements')?.split(',').where((x) => x.isNotEmpty),
  };

  int get lifetimeLines => _int('lifetimeLines');
  int get lifetimeGems => _int('lifetimeGems');

  Future<void> addLifetime({int lines = 0, int gems = 0}) async {
    if (lines > 0) await _store.set('lifetimeLines', lifetimeLines + lines);
    if (gems > 0) await _store.set('lifetimeGems', lifetimeGems + gems);
  }

  AchievementStats get achievementStats => AchievementStats(
    lifetimeLines: lifetimeLines,
    lifetimeGems: lifetimeGems,
    journeyLevelsDone: journeyLevel - 1,
    journeyStars: journeyStars.values.fold(0, (a, b) => a + b),
    dailyStreak: dailyStreak,
  );

  /// Unlocks [candidates] not yet earned, pays coins, and returns the new ones.
  Future<List<Achievement>> unlock(Iterable<Achievement> candidates) async {
    final have = unlockedAchievements;
    final fresh = [
      for (final a in candidates)
        if (!have.contains(a.id)) a,
    ];
    if (fresh.isEmpty) return fresh;
    await _set(
      'achievements',
      {...have, for (final a in fresh) a.id}.join(','),
    );
    await addCoins(Achievement.reward * fresh.length);
    return fresh;
  }

  // ------------------------------------------------------------ review prompt
  DateTime get firstOpenAt {
    final ms = _store.get('firstOpenAt') as int?;
    if (ms == null) {
      final now = DateTime.now();
      _store.set('firstOpenAt', now.millisecondsSinceEpoch);
      return now;
    }
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  DateTime? get lastReviewPromptAt => _time('lastReviewPromptAt');

  Future<void> markReviewPrompted() =>
      _set('lastReviewPromptAt', DateTime.now().millisecondsSinceEpoch);

  // -------------------------------------------------- free coins (ad), capped
  static const freeCoinAdsPerDay = 5;

  int get freeCoinAdsLeft {
    final today = Progression.dayKey(DateTime.now());
    if (_store.get('freeCoinsDay') != today) return freeCoinAdsPerDay;
    return (freeCoinAdsPerDay - _int('freeCoinsUsed')).clamp(
      0,
      freeCoinAdsPerDay,
    );
  }

  Future<void> useFreeCoinAd() async {
    final today = Progression.dayKey(DateTime.now());
    final used = _store.get('freeCoinsDay') == today
        ? _int('freeCoinsUsed')
        : 0;
    await _set('freeCoinsDay', today);
    await _set('freeCoinsUsed', used + 1);
  }

  // ---------------------------------------------------------------- missions
  DailyMissions? _missions;

  DailyMissions missions([DateTime? now]) {
    final today = Progression.dayKey(now ?? DateTime.now());
    if (_missions?.day != today) {
      _missions = DailyMissions.load(_str('missions'), today, level);
    }
    return _missions!;
  }

  /// Saves mission progress and pays out newly completed missions.
  Future<void> commitMissions(List<Mission> completed) async {
    for (final m in completed) {
      await addCoins(m.reward);
    }
    await _set('missions', missions().toJson());
  }

  // -------------------------------------------------------------- saved game
  Map<String, dynamic>? get savedGame => _json('savedGame');

  /// Journey level [n] as it was left unfinished, if it was. Kept per level,
  /// so replaying an old level can't erase progress on the newest one.
  Map<String, dynamic>? savedLevel(int n) => _json('savedLevel$n');

  Future<void> saveLevel(int n, Map<String, dynamic> json) =>
      _store.set('savedLevel$n', jsonEncode(json));

  Future<void> clearSavedLevel(int n) => _store.remove('savedLevel$n');

  Map<String, dynamic>? _json(String key) {
    final s = _str(key);
    if (s == null) return null;
    try {
      return jsonDecode(s) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  bool get hasSavedGame => _str('savedGame') != null;

  Future<void> saveGame(Map<String, dynamic> json) =>
      _store.set('savedGame', jsonEncode(json)); // no notify: called every move

  Future<void> clearSavedGame() async {
    await _store.remove('savedGame');
    notifyListeners();
  }
}
