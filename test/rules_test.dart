import 'dart:convert';
import 'dart:math';

import 'package:blox/ads/ad_policy.dart';
import 'package:blox/game/board.dart';
import 'package:blox/game/dealer.dart';
import 'package:blox/game/game_record.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/game/level.dart';
import 'package:blox/game/piece.dart';
import 'package:blox/game/rules.dart';
import 'package:blox/services/player_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size, SizedBox;

import 'difficulty_test.dart' show play;
import 'game_stats_test.dart' show make, services;
import 'simulated_players.dart';
import 'widget_test.dart' show gameApp, playUntilLost, setScreen;

/// Everything at the end of its limits that makes the game harder, or easier.
final hardest = Rules.read({
  for (final k in [Knob.mixSingle, Knob.mixTwo, Knob.mixThree, Knob.lineHelp])
    k.id: k.low,
  for (final k in [Knob.mixFive, Knob.mixBigSquare, Knob.mixZ, Knob.hardStart])
    k.id: k.high,
  for (final k in [Knob.hardNew, Knob.waveSize]) k.id: k.high,
  for (final k in [Knob.hardPointsNew, Knob.hardPointsStrong, Knob.helpStep])
    k.id: k.low,
});
final easiest = Rules.read({
  for (final k in [Knob.mixSingle, Knob.mixTwo, Knob.mixThree, Knob.lineHelp])
    k.id: k.high,
  for (final k in [Knob.mixFive, Knob.mixBigSquare, Knob.mixZ, Knob.hardStart])
    k.id: k.low,
  for (final k in [Knob.hardNew, Knob.hardStrong, Knob.waveSize]) k.id: k.low,
  for (final k in [Knob.hardPointsNew, Knob.hardPointsStrong, Knob.helpStep])
    k.id: k.high,
});

/// Plays the game of a [record] again, from nothing but its letters.
({Board board, int score, int lines, int revives, List<String> left}) replay(
  String record, {
  LevelSpec? level,
  Rules? rules,
}) {
  final board = level == null ? Board() : Board.fromCells(8, level.cells);
  final left = <String>[];
  var score = 0, lines = 0, revives = 0, combo = 0, sinceClear = 0;
  for (var i = 0; i < record.length; i += GameRecord.entry) {
    final three = record.substring(i, i + GameRecord.entry);
    if (three == GameRecord.revive) {
      board.clearFullestRows((rules ?? Rules.usual)[Knob.reviveRows].round());
      revives++;
      combo = sinceClear = 0;
      left.clear();
      continue;
    }
    if (three.endsWith('..')) {
      left.add(three[0]);
      continue;
    }
    final piece = Piece(kShapes[three.codeUnitAt(0) - 97].$1, 0);
    final place = GameRecord.places.indexOf(three[1]);
    expect(board.canPlace(piece, place ~/ 8, place % 8), isTrue);
    final cleared = board.place(piece, place ~/ 8, place % 8).linesCleared;
    if (cleared > 0) {
      combo = combo > 0 && sinceClear < GameState.comboGraceMoves
          ? combo + 1
          : 1;
      sinceClear = 0;
    } else if (++sinceClear >= GameState.comboGraceMoves) {
      combo = 0;
    }
    lines += cleared;
    score += piece.size + GameState.clearPoints(cleared, combo);
    if (cleared > 0 && board.filledCount == 0) {
      score += GameState.perfectClearBonus;
    }
  }
  return (
    board: board,
    score: score,
    lines: lines,
    revives: revives,
    left: left,
  );
}

void main() {
  group('the numbers of a test', () {
    test('names and limits are sound', () {
      expect({for (final k in Knob.values) k.id}.length, Knob.values.length);
      for (final k in Knob.values) {
        expect(k.id, matches(RegExp(r'^[a-z][a-z0-9_]{2,24}$')));
        expect(k.usual, inInclusiveRange(k.low, k.high), reason: k.id);
      }
      // The first ones belong to the kinds of blocks, in the same order.
      for (final kind in BlockKind.values) {
        expect(Knob.values[kind.index].id, 'mix_${kind.id}');
      }
      expect(kKinds.length, kShapes.length);
      for (final (i, (cells, _)) in kShapes.indexed) {
        expect(cells.length, switch (kKinds[i]) {
          BlockKind.single => 1,
          BlockKind.two => 2,
          BlockKind.three || BlockKind.corner => 3,
          BlockKind.five => 5,
          BlockKind.bigSquare => 9,
          _ => 4,
        }, reason: '$i');
      }
    });

    test('nothing, the usual values and unknown names change nothing', () {
      for (final values in [
        null,
        <String, String>{},
        {for (final k in Knob.values) k.id: '${k.usual}'},
        {'line_help': '', 'something_new': '7'},
      ]) {
        expect(identical(Rules.read(values), Rules.usual), isTrue);
      }
      expect(Rules.usual.label, 'usual');
      expect(Rules.usual.toJson(), isEmpty);
    });

    test('typing mistakes are not used, and can be seen', () {
      for (final bad in ['45', '-1', '0,6', 'NaN', 'Infinity', 'much']) {
        final r = Rules.read({'line_help': bad, 'mix_five': '0.5'});
        expect(r[Knob.lineHelp], Knob.lineHelp.usual, reason: bad);
        expect(r.label, 'mix_five=0.5 line_help=wrong');
      }
    });

    test('they survive being saved', () {
      for (final r in [
        Rules.read({'mix_l': 0.5, 'revive_rows': 4, 'gift_after': 'x'}),
        hardest,
        easiest,
      ]) {
        final back = Rules.read(
          jsonDecode(jsonEncode(r.toJson())) as Map<String, dynamic>,
        );
        expect(back.label, r.label);
        expect(back[Knob.reviveRows], r[Knob.reviveRows]);
      }
    });

    test('the mix follows them', () {
      double share(BlockKind kind, Map<String, Object> values) {
        final d = Dealer(Random(3), Rules.read(values));
        const n = 6000;
        return [
              for (var i = 0; i < n; i++)
                if (kKinds[shapeOf(d.piece(Dealer.even))] == kind) 1,
            ].length /
            n;
      }

      expect(share(BlockKind.bigSquare, {'mix_big_square': 0}), 0);
      for (final kind in BlockKind.values) {
        final usual = share(kind, {}), id = 'mix_${kind.id}';
        expect(share(kind, {id: 2}), greaterThan(1.5 * usual), reason: id);
        expect(share(kind, {id: 0.5}), lessThan(0.7 * usual), reason: id);
      }
    });

    test('the difficulty follows them', () {
      double at(Map<String, Object> values, {int score = 2000, int help = 0}) =>
          Dealer.challenge(
            score: score,
            hands: 9,
            skill: 0.5,
            assist: help,
            rules: Rules.read(values),
          );
      final usual = at({});
      expect(at({'hard_start': 0.3}, score: 0), closeTo(0.3, 0.001));
      expect(at({'hard_new': 0.7}), greaterThan(usual));
      expect(at({'hard_strong': 0.8}), lessThan(usual));
      expect(at({'hard_points_new': 3000}), lessThan(usual));
      expect(at({'hard_points_strong': 500}), greaterThan(usual));
      expect(at({'help_step': 0.3}, help: 1), lessThan(at({}, help: 1)));
      double wave(Map<String, Object> values) {
        final all = [
          for (var h = 0; h < 90; h++)
            Dealer.challenge(
              score: 9000,
              hands: h,
              skill: 0.5,
              rules: Rules.read(values),
            ),
        ];
        return all.reduce(max) - all.reduce(min);
      }

      expect(wave({'wave_size': 0}), closeTo(0, 0.001));
      expect(wave({'wave_size': 0.2}), greaterThan(wave({}) + 0.05));
      final journey = GameState(
        level: LevelSpec.generate(4),
        rules: Rules.read({'hard_journey': 0.4}),
      );
      expect(journey.challenge, 0.4);
    });

    test('at both ends the game stays a game', () async {
      final hard = await play(average, 40, rules: hardest);
      final easy = await play(weak, 40, rules: easiest);
      final weakest = await play(weak, 60, rules: hardest);
      // Usual: about 107 and 62 moves.
      expect(hard.median, greaterThan(40));
      expect(weakest.median, greaterThan(20));
      expect(easy.median, inInclusiveRange(80, 260));
      for (final o in [hard, easy, weakest]) {
        expect(o.share, greaterThan(0.99), reason: 'hands can be finished');
        expect(o.slowest, lessThan(const Duration(milliseconds: 120)));
      }
    });

    test('full-screen ads never come closer than the limits', () {
      final usual = InterstitialPolicy.of(Rules.usual);
      const before = InterstitialPolicy();
      expect(usual.minLifetimeGames, before.minLifetimeGames);
      expect(usual.minGamesBetween, before.minGamesBetween);
      expect(usual.minGap, before.minGap);
      expect(usual.maxPerSession, before.maxPerSession);

      final most = InterstitialPolicy.of(
        Rules.read({
          'ads_first_games': Knob.adsFirstGames.low,
          'ads_games_between': Knob.adsGamesBetween.low,
          'ads_minutes_between': Knob.adsMinutesBetween.low,
          'ads_per_visit': Knob.adsPerVisit.high,
        }),
      );
      expect(most.minLifetimeGames, 3);
      expect(most.minGamesBetween, 2);
      expect(most.minGap, const Duration(minutes: 2));
      expect(most.maxPerSession, 5);
      // What no test can touch.
      expect(most.quietAfterRewarded, before.quietAfterRewarded);
      expect(most.minSessionAge, before.minSessionAge);
      // None means none, however long the visit.
      expect(
        InterstitialPolicy.of(Rules.read({'ads_per_visit': 0})).shouldShow(
          lifetimeGames: 90,
          gamesSinceLast: 90,
          lastInterstitialAt: null,
          lastRewardedAt: null,
          shownThisSession: 0,
          sessionStart: DateTime(2027, 1, 1, 10),
          justSetNewBest: false,
          now: DateTime(2027, 1, 1, 13),
        ),
        isFalse,
      );
      final wild = Rules.read({'ads_games_between': 0, 'ads_per_visit': 99});
      expect(InterstitialPolicy.of(wild).minGamesBetween, 3);
      expect(InterstitialPolicy.of(wild).maxPerSession, 4);
    });

    test('presents and second chances', () async {
      final p = PlayerProfile(MemoryStore({'poorGames': 2}));
      expect(p.freeReviveDue(), isFalse);
      await p.setRules({'gift_after': '2'});
      expect(p.freeReviveDue(), isTrue);

      final g = GameState(
        random: Random(1),
        rules: Rules.read({'revive_rows': 5}),
      );
      playUntilLost(g, Random(4));
      expect({for (final c in g.revive()) c.row}, hasLength(5));
    });
  });

  group('the record of a game', () {
    test('plays the same game again, to the last block', () {
      var lost = 0, revived = 0, won = 0;
      for (var n = 0; n < 60; n++) {
        final level = n % 3 == 2 ? LevelSpec.generate(3 + n) : null;
        final rules = n.isEven
            ? Rules.usual
            : Rules.read({'revive_rows': 4, 'mix_z': 2});
        var g = GameState(random: Random(n), level: level, rules: rules);
        final r = Random(n + 1), bot = [weak, average][n % 2];
        while (g.movesMade < 400 && !g.levelComplete) {
          if (g.isGameOver) {
            if (!g.canRevive) break;
            g.revive();
            continue;
          }
          final (i, y, x) = bot.pick(g, r);
          g.place(i, y, x);
          // Now and then the app is closed and opened again.
          if (r.nextInt(40) == 0) {
            g = GameState.fromJson(
              jsonDecode(jsonEncode(g.toJson())) as Map<String, dynamic>,
            )!;
          }
        }
        final record = g.record!;
        final again = replay(record, level: level, rules: g.rules);
        expect(again.score, g.score, reason: 'game $n');
        expect(again.lines, g.linesClearedTotal);
        expect(again.revives, g.revivesUsed);
        expect(
          [for (final c in again.board.cells) c == null],
          [for (final c in g.board.cells) c == null],
        );
        expect(again.left, [
          for (final p in g.tray)
            if (p != null) GameRecord.letter(p),
        ]);
        expect(record.length % 3, 0);
        if (g.isGameOver) lost++;
        if (g.levelComplete) won++;
        revived += g.revivesUsed;
      }
      expect(min(lost, min(won, revived)), greaterThan(8));
    });

    test('thinking time, up to 35 seconds', () {
      final r = GameRecord(), p = Piece(kShapes.first.$1, 0);
      for (final s in [0, 9, 10, 35, 500, -3]) {
        r.placed(p, 7, 7, Duration(seconds: s));
      }
      expect(r.saved, 'a_0a_9a_aa_za_za_0');
    });

    test('a new game starts a new one', () {
      final g = GameState(random: Random(1));
      playUntilLost(g, Random(2));
      expect(g.record!.length, greaterThan(30));
      g.newGame();
      expect(g.record, hasLength(9), reason: 'three blocks not yet placed');
      expect(g.record, matches(RegExp(r'^([a-y]\.\.){3}$')));
    });

    test('a game begun in an older version has none', () {
      final g = GameState(random: Random(1));
      final json = g.toJson()..remove('record');
      final old = GameState.fromJson(json)!;
      expect(old.record, isNull);
      final (i, y, x) = average.pick(old, Random(1));
      expect(old.place(i, y, x), isTrue);
      expect(old.record, isNull);
      expect(old.toJson().containsKey('record'), isFalse);
      old.newGame();
      expect(old.record, isNotNull);
    });

    test('it never makes a saved game heavy', () {
      final r = GameRecord(), p = Piece(kShapes.last.$1, 0);
      for (var i = 0; i < 9000; i++) {
        r.placed(p, 0, 0, Duration.zero);
      }
      expect(r.saved.length, GameRecord.maxEntries * GameRecord.entry);
    });
  });

  group('taking part in a test', () {
    test('only those who are counted are even asked about', () async {
      // Europe, not answered yet.
      final (stats, sink, p) = make();
      sink.console = {'line_help': '0.6'};
      await stats.start(Future.value(true));
      stats
        ..leave()
        ..back();
      await pumpEventQueue();
      expect(sink.asked, 0);
      expect(p.rules, Rules.usual);

      await stats.choose(true);
      await pumpEventQueue();
      expect(sink.asked, 1);
      expect(p.rules.label, 'line_help=0.6');
      expect(sink.groups['test_group'], 'line_help=0.6');

      // Switched off: back to the usual game, and nobody is asked again.
      await stats.choose(false);
      stats
        ..leave()
        ..back();
      await pumpEventQueue();
      expect(p.rules, Rules.usual);
      expect(sink.asked, 1);
    });

    test(
      'without internet the last answer stays, also after a restart',
      () async {
        final store = <String, Object>{'statsMustAsk': false};
        final (stats, sink, p) = make(stored: store);
        sink.console = {'hard_start': '0.05'};
        await stats.start(Future.value(false));
        await pumpEventQueue();
        expect(p.rules[Knob.hardStart], 0.05);

        sink.console = null;
        stats
          ..leave()
          ..back();
        await pumpEventQueue();
        expect(sink.asked, greaterThan(1));
        expect(p.rules[Knob.hardStart], 0.05);

        // The test has ended.
        sink.console = {'hard_start': '0.15'};
        stats
          ..leave()
          ..back();
        await pumpEventQueue();
        expect(p.rules, Rules.usual);
        expect(sink.groups['test_group'], 'usual');
      },
    );

    test('the phone remembers it', () async {
      final memory = MemoryStore();
      await PlayerProfile(memory).setRules({'mix_five': '0', 'mix_z': 'oops'});
      expect(PlayerProfile(memory).rules.label, 'mix_five=0 mix_z=wrong');
      await PlayerProfile(memory).setRules(null);
      expect(PlayerProfile(memory).rules, Rules.usual);
      expect(memory.get('rules'), isNull);
    });

    test('what is sent: the test, the end and the whole game', () async {
      final (stats, sink, p) = make(stored: {'statsMustAsk': false});
      sink.console = {'line_help': '0.6', 'mix_five': '0.5'};
      await stats.start(Future.value(false));
      await pumpEventQueue();
      final g = GameState(random: Random(5), rules: p.rules);
      stats.gameStart(g, saved: false);
      playUntilLost(g, Random(6));
      stats.gameEnd(g, 'lost');
      for (final name in ['game_start', 'game_end', 'game_blocks']) {
        expect(sink.of(name).first['test'], 'mix_five=0.5 line_help=0.6');
      }
      final end = sink.of('game_end').single;
      expect(end['fill'], (100 * g.board.fillRatio).round());
      expect(end['stuck'], isNotEmpty);
      for (final kind in '${end['stuck']}'.split(' + ')) {
        expect([for (final k in BlockKind.values) k.id], contains(kind));
      }
      final blocks = sink.of('game_blocks').single;
      expect(
        [
          for (final e in blocks.entries)
            if (e.key.startsWith('b')) e.value,
        ].join(),
        g.record,
      );
      sink.expectValid();
    });

    test(
      'a very long game is sent in parts, a game without a move not',
      () async {
        final (stats, sink, _) = make(stored: {'statsMustAsk': false});
        await stats.start(Future.value(false));
        final g = GameState(random: Random(5));
        stats.gameEnd(g, 'given_up');
        expect(sink.of('game_blocks'), isEmpty);

        final json = g.toJson()..['record'] = 'aA0' * 1300;
        final long = GameState.fromJson({...json, 'moves': 1300})!;
        stats.gameEnd(long, 'given_up');
        final parts = sink.of('game_blocks');
        expect([for (final p in parts) p['part']], [1, 2, 3]);
        expect(
          [
            for (final p in parts)
              for (final e in p.entries)
                if (e.key.startsWith('b')) e.value,
          ].join(),
          long.record,
        );
        sink.expectValid();
      },
    );

    testWidgets('it counts from the next game, never in the middle of one', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final (app, sink) = services(
        stored: {'tutorialDone': true, 'statsMustAsk': false, 'bestScore': 100},
      );
      await app.stats.start(Future.value(false));
      final game = GameState(random: Random(3), rules: app.profile.rules);
      await tester.pumpWidget(gameApp(app, game));
      await tester.pump();

      sink.console = {'line_help': '0.7'};
      app.stats
        ..leave()
        ..back();
      await tester.pump();
      expect(app.profile.rules.label, 'line_help=0.7');
      expect(game.rules, Rules.usual);

      playUntilLost(game, Random(7));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      if (find.text('No thanks').evaluate().isNotEmpty) {
        await tester.tap(find.text('No thanks'));
        await tester.pumpAndSettle();
      }
      expect(sink.of('game_end').single['test'], 'usual');
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(game.rules.label, 'line_help=0.7');
      expect(sink.of('game_start').last['test'], 'line_help=0.7');
      await tester.pumpWidget(const SizedBox());
    });
  });
}
