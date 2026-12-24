import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:blox/services/cloud_save.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/services/progression.dart';
import 'package:blox/services/saved_progress.dart';
import 'package:flutter_test/flutter_test.dart';

/// Google's side: one save for each account, with a number that grows at every
/// change.
class FakeGoogle {
  final saves = <String, (int, String)>{};
  int written = 0;
}

/// Google Play Games on one phone. Like the real thing it answers without
/// internet from its own copy, saves later, and reports two versions when
/// another phone was faster.
class FakeCloud implements CloudStore {
  FakeCloud(this.google, this.mark, {this.who = 'ann'});
  final FakeGoogle google;
  String mark, who;
  bool setUp = true, connected = true, answers = true;

  /// What the player says when Google asks.
  bool says = true;
  bool internet = true;

  /// The line breaks just before the next save.
  bool breaks = false;

  /// Runs right after opening, before this phone saves: the moment for another
  /// phone to be faster.
  Future<void> Function()? meanwhile;

  final _copies = <String, String>{};
  final _seen = <String, int>{};
  final _waiting = <String>{};
  bool _conflict = false, _isOpen = false;
  final notes = <(String, Duration)>[];
  int opened = 0;

  @override
  Future<({String mark, bool connected})?> start() async =>
      setUp ? (mark: mark, connected: connected) : null;

  @override
  Future<bool> connect() async => connected = says;

  @override
  Future<String> player() async =>
      connected ? who : throw StateError('signed out');

  void _put(String text) {
    final n = (google.saves[who]?.$1 ?? 0) + 1;
    google.saves[who] = (n, text);
    google.written++;
    _seen[who] = n;
    _copies[who] = text;
    _waiting.remove(who);
  }

  @override
  Future<List<String>> open() async {
    if (!answers) throw StateError('no answer');
    opened++;
    _isOpen = true;
    _conflict = false;
    final there = google.saves[who], here = _copies[who];
    if (internet) {
      if (_waiting.contains(who)) {
        if ((there?.$1 ?? 0) > (_seen[who] ?? 0)) {
          _conflict = true;
          return [there!.$2, here!];
        }
        _put(here!);
      } else if (there != null) {
        _copies[who] = there.$2;
        _seen[who] = there.$1;
      }
    }
    final found = [?_copies[who]];
    final other = meanwhile;
    meanwhile = null;
    await other?.call();
    return found;
  }

  @override
  Future<List<String>?> save(
    String text, {
    required String about,
    required Duration played,
  }) async {
    if (!_isOpen) throw StateError('nothing is open');
    if (breaks) {
      breaks = false;
      _isOpen = false;
      throw StateError('gone');
    }
    notes.add((about, played));
    if (_conflict) {
      if (!internet) throw StateError('no internet');
      _conflict = false;
      _put(text);
      return [text]; // resolved, and open again
    }
    _isOpen = false;
    _copies[who] = text;
    if (internet && (google.saves[who]?.$1 ?? 0) == (_seen[who] ?? 0)) {
      _put(text);
    } else {
      _waiting.add(who);
    }
    return null;
  }

  @override
  Future<void> close() async => _isOpen = false;
}

/// The phone's memory. Writes stop when the game is killed.
class PhoneMemory implements KeyValueStore {
  PhoneMemory([Map<String, Object>? data]) : data = {...?data};
  final Map<String, Object> data;
  int? writesLeft;

  bool get _dead {
    final left = writesLeft;
    if (left == null) return false;
    writesLeft = left - 1;
    return left <= 0;
  }

  // What the running game sees; [data] is what is left after it was killed.
  late Map<String, Object> _seen = {...data};

  void restart() {
    writesLeft = null;
    _seen = {...data};
  }

  @override
  Object? get(String key) => _seen[key];
  @override
  Future<void> set(String key, Object value) async {
    _seen[key] = value;
    if (!_dead) data[key] = value;
  }

  @override
  Future<void> remove(String key) async {
    _seen.remove(key);
    if (!_dead) data.remove(key);
  }
}

class Phone {
  Phone(FakeGoogle google, String mark, {Map<String, Object>? data})
    : cloud = FakeCloud(google, mark),
      memory = PhoneMemory(data) {
    start();
  }
  final FakeCloud cloud;
  final PhoneMemory memory;
  late PlayerProfile profile;
  late CloudSave save;
  DateTime time = DateTime(2026, 12, 24, 12);

  /// The game starts (again).
  Future<void> start() {
    memory.restart();
    profile = PlayerProfile(memory);
    save = CloudSave(profile, store: cloud, now: () => time);
    return save.start();
  }

  Future<void> sync() => save.sync(always: true);

  /// Everything the player would miss.
  Map<String, Object?> get progress => {
    'coins': profile.coins,
    'xp': profile.xp,
    'games': profile.gamesPlayed,
    'played': profile.read('playedSeconds') ?? 0,
    'lines': profile.lifetimeLines,
    'gems': profile.lifetimeGems,
    'best': profile.bestScore,
    'level': profile.journeyLevel,
    'stars': {...profile.journeyStars},
    'themes': profile.ownedThemes.toList()..sort(),
    'achievements': profile.unlockedAchievements.toList()..sort(),
    'theme': profile.selectedTheme,
    'usual': profile.usualScore,
    'poor': profile.poorGames,
    'streak': profile.journeyWinStreak,
    'daily': [profile.lastDailyClaimDay, profile.dailyStreak],
    'game': profile.savedGame,
    'level game': profile.savedLevel(profile.journeyLevel),
    'tutorial': profile.tutorialDone,
  };
}

Map<String, dynamic> game(int score, {int? level}) => {
  'v': 1,
  'score': score,
  'level': ?level,
};

/// Somebody who has played for a while.
Future<void> playALot(PlayerProfile p) async {
  await p.setTutorialDone();
  await p.addCoins(900);
  await p.submitScore(4200);
  await p.recordClassicResult(4200);
  await p.addXp(2500);
  await p.onGameFinished(const Duration(minutes: 7));
  await p.addLifetime(lines: 300, gems: 12);
  for (var n = 1; n <= 6; n++) {
    await p.completeLevel(n, 1 + n % 3);
  }
  await p.buyTheme('sakura', 500);
  await p.selectTheme('sakura');
  await p.claimDaily(now: DateTime(2026, 12, 24));
  await p.saveGame(game(1234));
  await p.saveLevel(7, game(50, level: 7));
}

void main() {
  test('a new phone goes on where the old one stopped', () async {
    final google = FakeGoogle();
    final old = Phone(google, 'old');
    await old.save.start();
    await playALot(old.profile);
    await old.sync();
    expect(old.save.saved, isTrue);
    expect(old.save.takeNews(playing: true), isFalse);
    expect(old.cloud.notes.last.$1, contains('4200'));
    expect(old.cloud.notes.last.$2, const Duration(minutes: 7));

    final fresh = Phone(google, 'new');
    await pumpEventQueue();
    expect(fresh.progress, old.progress);
    expect(fresh.profile.journeyLevel, 7);
    expect(fresh.profile.savedGame!['score'], 1234);
    expect(fresh.save.takeNews(playing: false), isTrue);
    expect(fresh.save.takeNews(playing: true), isFalse, reason: 'told once');

    // And back again.
    await fresh.profile.addCoins(100);
    await fresh.profile.completeLevel(7, 3);
    await fresh.profile.clearSavedLevel(7);
    await fresh.profile.clearSavedGame();
    await fresh.sync();
    await old.sync();
    expect(old.progress, fresh.progress);
    expect(old.profile.journeyLevel, 8);
    expect(old.profile.hasSavedGame, isFalse);
    expect(old.save.takeNews(playing: false), isFalse);
  });

  test('a new player is not welcomed back, and saves nothing yet', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    await a.sync();
    expect(a.save.takeNews(playing: true), isFalse);
    expect(a.save.saved, isTrue);
    expect(google.saves, isEmpty);
  });

  test('nothing new means nothing written', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    await playALot(a.profile);
    await a.sync();
    final b = Phone(google, 'b');
    await pumpEventQueue();
    final written = google.written;
    for (var i = 0; i < 3; i++) {
      await a.sync();
      await b.sync();
      await a.start();
      await b.start();
    }
    expect(google.written, written);
  });

  test('two phones that both played before are added up', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a')..cloud.connected = false;
    final b = Phone(google, 'b')..cloud.connected = false;
    await a.start();
    await b.start();
    await a.profile.addCoins(300);
    await a.profile.submitScore(1000);
    await a.profile.onGameFinished();
    await b.profile.addCoins(50);
    await b.profile.submitScore(2000);
    await b.profile.onGameFinished();
    await b.profile.onGameFinished();
    expect(await a.save.connect(), isTrue);
    expect(await b.save.connect(), isTrue);
    await a.sync();
    for (final p in [a, b]) {
      expect(p.profile.coins, 350);
      expect(p.profile.bestScore, 2000);
      expect(p.profile.gamesPlayed, 3);
    }
  });

  test('the game in front goes on elsewhere: the player hears of it', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    await a.profile.saveGame(game(100));
    await a.sync();
    final b = Phone(google, 'b');
    await pumpEventQueue();
    b.save.takeNews(playing: false);
    await b.profile.saveGame(game(900));
    await b.sync();
    await a.sync();
    expect(a.profile.savedGame!['score'], 900);
    expect(a.save.takeNews(playing: true), isTrue);
    // Coins alone are no reason to interrupt anyone.
    await b.profile.addCoins(5);
    await b.sync();
    await a.sync();
    expect(a.profile.coins, 5);
    expect(a.save.takeNews(playing: true), isFalse);
  });

  test('two unfinished games at once: the longer one stays', () async {
    for (final (here, there) in [(700, 200), (200, 700)]) {
      final google = FakeGoogle();
      final a = Phone(google, 'a'), b = Phone(google, 'b');
      await pumpEventQueue();
      await a.profile.saveGame(game(here));
      await b.profile.saveGame(game(there));
      await a.sync();
      await b.sync();
      await a.sync();
      expect(a.profile.savedGame!['score'], 700);
      expect(b.profile.savedGame!['score'], 700);
    }
  });

  test(
    'without internet it is saved later, and two versions are joined',
    () async {
      final google = FakeGoogle();
      final a = Phone(google, 'a'), b = Phone(google, 'b');
      await pumpEventQueue();
      a.cloud.internet = false;
      await a.profile.addCoins(10);
      await a.sync();
      expect(google.saves, isEmpty);
      await b.profile.addCoins(7);
      await b.sync();
      a.cloud.internet = true;
      await a.sync(); // finds two versions
      await b.sync();
      expect(a.profile.coins, 17);
      expect(b.profile.coins, 17);
    },
  );

  test('another phone saves in the very same moment', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a'), b = Phone(google, 'b');
    await pumpEventQueue();
    await a.profile.addCoins(10);
    await b.profile.addCoins(7);
    a.cloud.meanwhile = b.sync;
    await a.sync();
    await a.sync();
    await b.sync();
    expect(a.profile.coins, 17);
    expect(b.profile.coins, 17);
  });

  test('any two saves join the same way in any order', () {
    final r = Random(5);
    Map<String, dynamic> any() {
      Map<String, int> some(String prefix, int max) => {
        for (var i = 0; i < 4; i++)
          if (r.nextBool()) '$prefix$i': r.nextInt(max),
      };
      return {
        'v': 1,
        'parts': {
          for (final d in ['a', 'b', 'c'])
            if (r.nextBool()) d: [r.nextInt(3), some('k', 5)],
        },
        'single': {
          for (final k in ['theme', 'savedGame', 'x'])
            if (r.nextBool())
              k: [
                r.nextInt(3),
                switch (k) {
                  _ when r.nextInt(4) == 0 => null,
                  'theme' => 'dawn${r.nextInt(3)}',
                  'x' => r.nextInt(9),
                  _ => jsonEncode(game(r.nextInt(4), level: r.nextInt(3))),
                },
              ],
        },
        'top': {'bestScore': r.nextInt(9), 'stars': some('', 4)},
      };
    }

    String text(dynamic v) => jsonEncode(SavedProgress.join(v, v));
    dynamic join(dynamic a, dynamic b) => SavedProgress.join(a, b);
    for (var i = 0; i < 3000; i++) {
      final (a, b, c) = (any(), any(), any());
      expect(text(join(a, b)), text(join(b, a)));
      expect(text(join(join(a, b), c)), text(join(a, join(b, c))));
      expect(text(join(join(a, b), b)), text(join(a, b)));
      expect(text(join(a, {})), text(a));
    }
  });

  // The heart of it: three phones play, spend, lose the internet, are killed
  // in the middle of saving and start again, in a random order. In the end
  // every coin and every level is there exactly once, on all of them.
  test('three phones in any order: nothing lost, nothing doubled', () async {
    for (var seed = 0; seed < 250; seed++) {
      final r = Random(seed);
      final google = FakeGoogle();
      final phones = [for (final m in 'abc'.split('')) Phone(google, m)];
      await pumpEventQueue();
      final sums = {'coins': 0, 'xp': 0, 'games': 0, 'lines': 0, 'gems': 0};
      var best = 0, topLevel = 1;
      final themes = <String>{}, stars = <int, int>{};

      // Enough to never run into debts.
      await phones.first.profile.addCoins(100000);
      sums['coins'] = 100000;
      for (final p in phones) {
        await p.sync();
      }

      for (var step = 0; step < 60; step++) {
        final phone = phones[r.nextInt(3)], p = phone.profile;
        final before = phone.progress, what = r.nextInt(14);
        switch (what) {
          case 0:
            await p.addCoins(r.nextInt(50));
          case 1:
            await p.spendCoins(r.nextInt(80));
          case 2:
            final score = r.nextInt(3000);
            await p.recordClassicResult(score);
            await p.submitScore(score);
            await p.clearSavedGame();
            await p.addXp(score);
            await p.onGameFinished(Duration(seconds: r.nextInt(300)));
            best = max(best, score);
          case 3:
            final n = 1 + r.nextInt(p.journeyLevel), won = 1 + r.nextInt(3);
            await p.completeLevel(n, won);
            await p.clearSavedLevel(n);
            stars[n] = max(stars[n] ?? 0, won);
            topLevel = max(topLevel, n + 1);
          case 4:
            await p.saveGame(game(r.nextInt(5000)));
          case 5:
            await p.saveLevel(
              p.journeyLevel,
              game(r.nextInt(500), level: p.journeyLevel),
            );
          case 6:
            await p.addLifetime(lines: r.nextInt(9), gems: r.nextInt(3));
          case 7:
            final id = 'theme${r.nextInt(6)}';
            if (await p.buyTheme(id, 100)) themes.add(id);
            await p.selectTheme(id);
          case 8:
            await p.failLevel();
          case 9:
            phone.cloud.internet = r.nextInt(3) > 0;
          case 10:
            phone.cloud.breaks = true;
            await phone.sync();
          case 11:
            // Killed somewhere in the middle, then started again.
            phone.memory.writesLeft = r.nextInt(14);
            await phone.sync();
            await phone.start();
          default:
            if (r.nextInt(4) == 0) {
              final other = phones.indexOf(phone) + 1 + r.nextInt(2);
              phone.cloud.meanwhile = phones[other % 3].sync;
            }
            await phone.sync();
            phone.cloud.meanwhile = null;
        }
        if (what > 8) continue;
        // Playing changes the sums, saving must not.
        for (final k in sums.keys) {
          sums[k] =
              sums[k]! + (phone.progress[k]! as int) - (before[k]! as int);
        }
      }

      for (var round = 0; round < 3; round++) {
        for (final phone in phones) {
          phone.cloud
            ..internet = true
            ..breaks = false
            ..meanwhile = null;
          await phone.sync();
        }
      }
      for (final phone in phones) {
        final reason = 'seed $seed';
        expect(phone.progress, phones.first.progress, reason: reason);
        for (final k in sums.keys) {
          expect(phone.progress[k], sums[k], reason: '$reason $k');
        }
        expect(phone.profile.bestScore, best, reason: reason);
        expect(phone.profile.journeyLevel, topLevel, reason: reason);
        expect(phone.profile.journeyStars, stars, reason: reason);
        expect(phone.profile.ownedThemes, containsAll(themes), reason: reason);
        // What the phone remembers survives a restart.
        final shown = phone.progress;
        await phone.start();
        expect(phone.progress, shown, reason: reason);
      }
    }
  });

  // A trick with two phones may gain a few coins. Nobody ends up in debt.
  test('coins spent twice without internet leave no debts', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a'), b = Phone(google, 'b');
    await pumpEventQueue();
    await a.profile.addCoins(500);
    await a.sync();
    await b.sync();
    a.cloud.internet = b.cloud.internet = false;
    expect(await a.profile.buyTheme('sakura', 500), isTrue);
    expect(await b.profile.buyTheme('forest', 500), isTrue);
    a.cloud.internet = b.cloud.internet = true;
    for (var i = 0; i < 3; i++) {
      await a.sync();
      await b.sync();
    }
    final left = a.profile.coins;
    expect(left, inInclusiveRange(0, 500));
    for (final p in [a.profile, b.profile]) {
      expect(p.coins, left);
      expect(p.ownedThemes, containsAll(['sakura', 'forest']));
    }
    await a.profile.addCoins(40);
    await a.sync();
    await b.sync();
    expect(a.profile.coins, left + 40);
    expect(b.profile.coins, left + 40);
  });

  test('a backup on a new phone counts nothing twice', () async {
    final google = FakeGoogle();
    final old = Phone(google, 'old');
    await pumpEventQueue();
    await playALot(old.profile);
    await old.sync();
    final backup = {...old.memory.data};
    // The old phone goes on for a while after the backup was made.
    await old.profile.addCoins(33);
    await old.sync();
    final coins = old.profile.coins;

    final fresh = Phone(google, 'new', data: backup);
    await pumpEventQueue();
    expect(fresh.profile.coins, coins);
    await fresh.profile.addCoins(1);
    await fresh.sync();
    await old.profile.addCoins(1);
    await old.sync();
    await fresh.sync();
    expect(old.profile.coins, coins + 2);
    expect(fresh.profile.coins, coins + 2);
  });

  test('a phone that lost its memory never empties the save', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    await playALot(a.profile);
    await a.sync();
    final before = a.progress;
    a.memory.data.clear(); // the same installation, everything else gone
    await a.start();
    expect(a.progress, before);
    await a.sync();
    expect(a.progress, before);
  });

  test('two Google accounts on one phone stay apart', () async {
    final google = FakeGoogle();
    final phone = Phone(google, 'a');
    await pumpEventQueue();
    await playALot(phone.profile);
    await phone.sync();
    await phone.profile.addCoins(11); // not saved yet
    final anns = phone.progress;

    // Bob has a save of his own.
    final his = Phone(google, 'b')..cloud.who = 'bob';
    await his.start();
    await his.profile.addCoins(3);
    await his.profile.submitScore(70);
    await his.sync();
    phone.cloud.who = 'bob';
    await phone.start();
    expect(phone.progress, {...his.progress, 'tutorial': true});
    expect(phone.profile.coins, 3);
    expect(phone.profile.hasSavedGame, isFalse);
    expect(phone.save.takeNews(playing: false), isTrue);
    await phone.profile.addCoins(1);
    await phone.sync();

    // Ann is back, with the coins that were not saved.
    phone.cloud.who = 'ann';
    await phone.start();
    expect(phone.progress, anns);
    final other = Phone(google, 'c');
    await pumpEventQueue();
    expect(other.progress, anns);

    // Somebody without a save keeps playing with what is there.
    phone.cloud.who = 'cy';
    await phone.start();
    expect(phone.progress, anns);
    expect(google.saves.keys, containsAll(['ann', 'bob', 'cy']));
    await his.sync();
    expect(his.profile.coins, 4);
  });

  test('a save it does not understand is never touched', () async {
    for (final text in ['broken', '{"v":99,"top":{"bestScore":5}}', '[]']) {
      final google = FakeGoogle()..saves['ann'] = (1, text);
      final a = Phone(google, 'a');
      await pumpEventQueue();
      await a.profile.addCoins(5);
      await a.sync();
      expect(google.saves['ann'], (1, text));
      expect(a.profile.coins, 5);
      expect(a.save.saved, isFalse);
    }
  });

  test('later versions of the game may add to the save', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    await playALot(a.profile);
    await a.sync();
    final more = jsonDecode(google.saves['ann']!.$2) as Map<String, dynamic>;
    more['pets'] = {'cat': 1};
    (more['single'] as Map)['hat'] = [4, 'red'];
    google.saves['ann'] = (9, jsonEncode(more));
    await a.profile.addCoins(1);
    await a.sync();
    final after = jsonDecode(google.saves['ann']!.$2) as Map<String, dynamic>;
    expect(google.saves['ann']!.$1, 10);
    expect(after['pets'], {'cat': 1});
    expect((after['single'] as Map)['hat'], [4, 'red']);
  });

  test('settings, choices and ad limits never leave the phone', () async {
    final google = FakeGoogle();
    final a = Phone(
      google,
      'a',
      data: {
        'terms': PlayerProfile.termsVersion,
        'statsAnswer': true,
        'statsMustAsk': true,
        'ageGroup': 'teen',
        'soundOn': false,
        'pc': 'secret pacing',
        'playLog': 'log',
        'rules': '{"line_help":0.6}',
        'adsWatched': 7,
        'firstOpenAt': 123,
      },
    );
    await pumpEventQueue();
    await playALot(a.profile);
    await a.sync();
    final text = google.saves['ann']!.$2;
    for (final key in a.memory.data.keys) {
      if (const {
        'terms',
        'statsAnswer',
        'statsMustAsk',
        'ageGroup',
        'soundOn',
        'pc',
        'playLog',
        'rules',
        'adsWatched',
        'firstOpenAt',
        'missions',
        'cloud',
      }.contains(key)) {
        expect(text, isNot(contains('"$key"')), reason: key);
      }
    }
    expect(text, isNot(contains('secret')));
    expect(text, isNot(contains('ann')), reason: 'whose it is stays here');
    expect(text.length, lessThan(3000));
  });

  test('saves at most every few minutes, and always when leaving', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    final opened = a.cloud.opened;
    await a.profile.addCoins(1);
    await a.save.sync();
    expect(a.cloud.opened, opened);
    a.time = a.time.add(const Duration(minutes: 4));
    await a.save.sync();
    expect(a.cloud.opened, opened + 1);
    await a.save.sync(always: true);
    expect(a.cloud.opened, opened + 2);
  });

  test('without Google the game stays as it is', () async {
    final google = FakeGoogle();
    // No Play Games ID in this build.
    final a = Phone(google, 'a')..cloud.setUp = false;
    await a.start();
    await a.sync();
    expect(a.save.available, isFalse);
    expect(a.save.shouldRemind, isFalse);
    // Not signed in, and the player says no.
    final b = Phone(google, 'b')
      ..cloud.connected = false
      ..cloud.says = false;
    await b.start();
    expect(b.save.available, isTrue);
    expect(await b.save.connect(), isFalse);
    expect(b.save.saved, isFalse);
    // Signed in, but Google doesn't answer.
    b.cloud
      ..says = true
      ..answers = false;
    expect(await b.save.connect(), isFalse);
    b.cloud.answers = true;
    expect(await b.save.connect(), isTrue);
    expect(b.cloud.opened, 1);
  });

  test('what happens during a save is saved right after it', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a');
    await pumpEventQueue();
    await a.profile.addCoins(1);
    // Opened already when the next coins come and the player leaves.
    late Future<void> leaving;
    a.cloud.meanwhile = () async {
      scheduleMicrotask(() {
        a.profile.addCoins(10);
        leaving = a.sync();
      });
    };
    await a.sync();
    await leaving;
    final b = Phone(google, 'b');
    await pumpEventQueue();
    expect(b.profile.coins, 11);
  });

  test('says "saved" only as long as that is true', () async {
    final a = Phone(FakeGoogle(), 'a');
    await pumpEventQueue();
    await a.sync();
    expect(a.save.saved, isTrue);
    a.cloud.connected = false; // signed out behind the game's back
    await a.sync();
    expect(a.save.saved, isFalse);
    expect(await a.save.connect(), isTrue);
    expect(a.save.saved, isTrue);
  });

  test('reminds twice at most, when there is something to lose', () async {
    final a = Phone(FakeGoogle(), 'a')..cloud.connected = false;
    await a.start();
    final asked = <int>[];
    for (var games = 0; games < 100; games++) {
      if (a.save.shouldRemind) {
        asked.add(games);
        a.save.reminded();
      }
      await a.profile.onGameStarted();
      await a.profile.onGameFinished();
    }
    expect(asked, [3, 25]);

    // Not at the start of the game, before anything was played.
    final b = Phone(FakeGoogle(), 'b', data: {'gamesPlayed': 50})
      ..cloud.connected = false;
    await b.start();
    expect(b.save.shouldRemind, isFalse);
    await b.profile.onGameStarted();
    expect(b.save.shouldRemind, isTrue);
  });

  test('the daily reward can be had once, not once for each phone', () async {
    final google = FakeGoogle();
    final a = Phone(google, 'a'), b = Phone(google, 'b');
    await pumpEventQueue();
    final today = DateTime(2026, 12, 24);
    expect(await a.profile.claimDaily(now: today), Progression.dailyRewards[0]);
    await a.sync();
    await b.sync();
    expect(b.profile.claimableDailyDay(today), isNull);
    expect(b.profile.claimableDailyDay(DateTime(2026, 12, 25)), 2);
  });
}
