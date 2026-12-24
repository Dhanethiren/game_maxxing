import 'dart:math';

import 'package:blox/ads/ad_service.dart';
import 'package:blox/game/board.dart';
import 'package:blox/game/dealer.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/game/level.dart';
import 'package:blox/game/piece.dart';
import 'package:blox/services/pacing.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/services/reward_offers.dart';
import 'package:blox/ui/dialogs.dart';
import 'package:blox/ui/game_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Size, SizedBox;

import 'game_stats_test.dart' show services;
import 'simulated_players.dart';
import 'widget_test.dart' show gameApp, playUntilLost, setScreen;

/// More games for a better look: --dart-define=GAMES=5
const many = int.fromEnvironment('GAMES', defaultValue: 1);

class Outcome {
  final moves = <int>[], scores = <int>[];
  int hands = 0, finishable = 0, helped = 0, free = 0;
  double heat = 0;
  Duration slowest = Duration.zero;

  int at(List<int> l, double p) =>
      ([...l]..sort())[(p * (l.length - 1)).round()];
  int get median => at(moves, .5);
  double get share => finishable / hands;
}

/// Plays Classic game after game as one person on one phone.
Future<Outcome> play(Bot bot, int games, {int seed = 0}) async {
  final p = PlayerProfile(MemoryStore()), out = Outcome();
  for (var n = 0; n < games * many; n++) {
    final g = GameState(random: Random(seed + n))
      ..assist = p.assistLevel
      ..skill = p.skill;
    final r = Random(seed + n + 999);
    if (g.assist > 0) out.helped++;
    if (p.freeReviveDue()) out.free++;
    var seen = 0;
    while (!g.isGameOver && g.movesMade < 1500) {
      if (g.hands != seen) {
        seen = g.hands;
        out.hands++;
        out.heat += g.challenge;
        if (Dealer.canFinish(g.board, [for (final x in g.tray) x!])) {
          out.finishable++;
        }
      }
      final (i, row, col) = bot.pick(g, r);
      final t = Stopwatch()..start();
      g.place(i, row, col);
      if (t.elapsed > out.slowest) out.slowest = t.elapsed;
    }
    await p.recordClassicResult(g.score);
    await p.submitScore(g.score);
    // The first few games find the player's level.
    if (n >= games * many ~/ 6) {
      out.moves.add(g.movesMade);
      out.scores.add(g.score);
    }
  }
  final o = out;
  // ignore: avoid_print
  print(
    '${bot.name}: moves ${o.at(o.moves, .1)} / ${o.median} / '
    '${o.at(o.moves, .9)}, score ${o.at(o.scores, .1)} / '
    '${o.at(o.scores, .5)} / ${o.at(o.scores, .9)}, '
    'finishable ${(100 * o.share).toStringAsFixed(2)}%, '
    'challenge ${(o.heat / o.hands).toStringAsFixed(2)}, '
    'skill ${p.skill.toStringAsFixed(2)}, helped ${o.helped}, '
    'free revive ${o.free} of ${games * many}, '
    'slowest deal ${o.slowest.inMilliseconds} ms',
  );
  return out;
}

void main() {
  group('how hard the next hand is', () {
    double at(int score, {double skill = 0.5, int hands = 9, int assist = 0}) =>
        Dealer.challenge(
          score: score,
          hands: hands,
          skill: skill,
          assist: assist,
        );

    test('easy at first, then harder, up to a limit', () {
      for (final skill in [0.0, 0.5, 1.0]) {
        expect(at(0, skill: skill), lessThan(0.2));
        expect(at(500, skill: skill), greaterThan(at(100, skill: skill)));
        expect(at(3000, skill: skill), greaterThan(at(500, skill: skill)));
        expect(
          at(1000000, skill: skill),
          closeTo(at(20000, skill: skill), .01),
        );
        expect(at(1000000, skill: skill), lessThanOrEqualTo(1));
      }
    });

    test('better players rise faster and further, help takes it back', () {
      expect(at(600, skill: 1), greaterThan(at(600, skill: 0) + 0.2));
      expect(at(9000, skill: 1), greaterThan(at(9000, skill: 0) + 0.3));
      expect(at(2000, assist: 1), lessThan(at(2000)));
      expect(at(2000, assist: 2), lessThan(at(2000, assist: 1)));
    });

    test('it comes in waves', () {
      final hands = [for (var h = 0; h < 18; h++) at(3000, hands: h)];
      final turns = [
        for (var i = 1; i < 17; i++)
          if ((hands[i] - hands[i - 1]).sign != (hands[i + 1] - hands[i]).sign)
            i,
      ];
      expect(turns.length, greaterThanOrEqualTo(3));
      expect(hands.reduce(max) - hands.reduce(min), greaterThan(0.1));
    });

    test('Journey stays even', () {
      final g = GameState(level: LevelSpec.generate(9), random: Random(1))
        ..score = 5000
        ..skill = 1;
      expect(g.challenge, Dealer.even);
    });

    test('a harder mix has bigger pieces', () {
      double size(double c) {
        final d = Dealer(Random(4));
        return [for (var i = 0; i < 3000; i++) d.piece(c).size]
                .reduce((a, b) => a + b) /
            3000;
      }

      expect(size(0.5), greaterThan(size(0) + 0.3));
      expect(size(1), greaterThan(size(0.5) + 0.8));
    });
  });

  test('canFinish agrees with trying everything', () {
    bool brute(Board b, List<Piece> left) {
      if (left.isEmpty) return true;
      for (final p in left) {
        for (var r = 0; r < 8; r++) {
          for (var c = 0; c < 8; c++) {
            if (!b.canPlace(p, r, c)) continue;
            final next = Board.fromCells(8, b.cells)..place(p, r, c);
            if (brute(next, [...left]..remove(p))) return true;
          }
        }
      }
      return false;
    }

    final r = Random(5), d = Dealer(r);
    var yes = 0, no = 0;
    for (var t = 0; t < 160; t++) {
      final b = Board();
      final fill = 0.62 + r.nextDouble() * 0.3;
      for (var i = 0; i < 64; i++) {
        if (r.nextDouble() < fill) b.setCell(i ~/ 8, i % 8, 0);
      }
      final hand = [for (var i = 0; i < 3; i++) d.piece(0.6)];
      final expected = brute(b, hand);
      expect(Dealer.canFinish(b, hand), expected, reason: '$t');
      expected ? yes++ : no++;
    }
    expect(min(yes, no), greaterThan(20));
  });

  group('simulated players', () {
    test('games have a natural length for everyone', () async {
      final w = await play(weak, 90), a = await play(average, 60);
      final s = await play(strong, 14);
      // Before: 35, 113 and 626 moves.
      expect(w.median, inInclusiveRange(40, 90));
      expect(a.median, inInclusiveRange(80, 160));
      expect(s.median, inInclusiveRange(110, 450));
      expect(s.at(s.scores, .5), greaterThan(2 * a.at(a.scores, .5)));
      expect(a.at(a.scores, .5), greaterThan(2 * w.at(w.scores, .5)));
      for (final o in [w, a, s]) {
        expect(o.share, greaterThan(0.99), reason: 'hands can be finished');
        expect(o.slowest, lessThan(const Duration(milliseconds: 120)));
      }
      // Help and presents are for bad runs, not for every day.
      expect(w.helped / 90 / many, lessThan(0.35));
      expect(a.free / 60 / many, lessThan(0.15));
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('every hand has a piece to play, however full the board', () {
      final r = Random(8), d = Dealer(r);
      for (var t = 0; t < 400; t++) {
        final b = Board();
        for (var i = 0; i < 64; i++) {
          if (r.nextDouble() < 0.5 + t / 800) b.setCell(i ~/ 8, i % 8, 0);
        }
        b.setCell(r.nextInt(8), r.nextInt(8), null);
        final hand = d.hand(b, r.nextDouble());
        expect(hand, hasLength(3));
        expect(hand.any(b.fitsAnywhere), isTrue);
      }
    });
  });

  group("the player's own level", () {
    test('follows the usual score, not one lucky game', () async {
      final p = PlayerProfile(MemoryStore());
      expect(p.skill, 0);
      for (var i = 0; i < 12; i++) {
        await p.recordClassicResult(2000);
        await p.submitScore(2000);
      }
      final before = p.skill;
      expect(before, inInclusiveRange(0.5, 0.7));
      await p.recordClassicResult(9000);
      await p.submitScore(9000);
      expect(p.skill, lessThan(before + 0.25));
      // Ordinary games after a lucky one are not "poor".
      await p.recordClassicResult(2000);
      await p.recordClassicResult(2000);
      expect(p.assistLevel, 0);
    });

    test('a player from an older version starts at half the best', () {
      final p = PlayerProfile(MemoryStore({'bestScore': 6000}));
      expect(p.usualScore, 3000);
    });

    test('never depends on ads', () async {
      final a = PlayerProfile(MemoryStore({'bestScore': 3000}));
      final b = PlayerProfile(MemoryStore({'bestScore': 3000}));
      for (var i = 0; i < 9; i++) {
        await b.onAdWatched();
        await b.onInterstitialShown();
      }
      expect(b.skill, a.skill);
      expect(b.assistLevel, a.assistLevel);
    });

    test('a game saved half-way goes on just as hard', () {
      final g = GameState(random: Random(2))..skill = 1;
      final r = Random(3);
      for (var i = 0; i < 40 && !g.isGameOver; i++) {
        final (s, y, x) = strong.pick(g, r);
        g.place(s, y, x);
      }
      final back = GameState.fromJson(g.toJson())!..skill = 1;
      expect(back.hands, g.hands);
      expect(back.challenge, g.challenge);
    });
  });

  group('revives', () {
    RewardOffers offers(Map<String, Object> stored) => RewardOffers(
      ads: SimulatedAdService(delay: Duration.zero),
      profile: PlayerProfile(MemoryStore(stored)),
      pacer: Pacer(random: Random(1)),
    );

    test('a second one only past the best score, for half the players', () {
      GameState game(int score, int best) => GameState(random: Random(1))
        ..bestBefore = best
        ..score = score;
      final on = offers({'testGroup': 1}), off = offers({'testGroup': 0});
      expect(on.secondRevive(game(1001, 1000)), isTrue);
      expect(on.secondRevive(game(1000, 1000)), isFalse);
      expect(on.secondRevive(game(150, 100)), isFalse, reason: 'first games');
      expect(off.secondRevive(game(1001, 1000)), isFalse);
      expect(offers({}).secondRevive(game(1001, 1000)), isFalse);
    });

    test('the group is drawn once and stays', () async {
      var ones = 0;
      for (var i = 0; i < 200; i++) {
        final p = PlayerProfile(MemoryStore());
        await p.joinTest(Random(i));
        final g = p.testGroup;
        await p.joinTest(Random(i + 1));
        await p.joinTest(Random(i + 2));
        expect(p.testGroup, g);
        ones += g;
      }
      expect(ones, inInclusiveRange(70, 130));
    });

    test('a long game is always worth an offer', () async {
      final o = offers({'bestScore': 10000});
      // Someone who always says no.
      for (var i = 0; i < 40; i++) {
        await o.recordAnswer(o.decide(OfferPlacement.revive), accepted: false);
      }
      final short = GameState(random: Random(1))..score = 100;
      final long = GameState(random: Random(1))
        ..score = 100
        ..played = const Duration(minutes: 6);
      expect([
        for (var i = 0; i < 9; i++) o.shouldOfferRevive(short),
      ], contains(false));
      expect([
        for (var i = 0; i < 9; i++) o.shouldOfferRevive(long),
      ], everyElement(isTrue));
    });

    test('free after three poor games, once a day', () async {
      final p = PlayerProfile(MemoryStore({'bestScore': 2000}));
      final today = DateTime(2027, 1, 5, 12);
      await p.recordClassicResult(100);
      await p.recordClassicResult(100);
      expect(p.freeReviveDue(today), isFalse);
      await p.recordClassicResult(100);
      expect(p.freeReviveDue(today), isTrue);
      await p.useFreeRevive(today);
      expect(p.freeReviveDue(today), isFalse);
      expect(p.freeReviveDue(today.add(const Duration(days: 1))), isTrue);
      await p.recordClassicResult(1900);
      expect(p.freeReviveDue(today.add(const Duration(days: 1))), isFalse);
    });

    testWidgets('the free one plays no ad and the game goes on', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      // Also without a connection.
      final ads = SimulatedAdService(delay: Duration.zero)..ready = false;
      final (app, sink) = services(
        ads: ads,
        stored: {
          'tutorialDone': true,
          'bestScore': 3000,
          'poorGames': 3,
          'statsMustAsk': false,
        },
      );
      await app.stats.start(Future.value(false));
      final game = GameState(random: Random(3));
      await tester.pumpWidget(gameApp(app, game));
      await tester.pump();
      playUntilLost(game, Random(7));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text("This one's on us"), findsOneWidget);
      await tester.tap(find.text('Play on'));
      await tester.pumpAndSettle();
      expect(game.isGameOver, isFalse);
      expect(ads.rewardedShown, 0);
      expect(sink.of('free_revive').single, {'yes': 1});
      expect(app.profile.freeReviveDue(), isFalse);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('near the best it says how many points are missing', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final (app, _) = services(
        stored: {'tutorialDone': true, 'bestScore': 1000},
      );
      await tester.pumpWidget(gameApp(app, GameState(random: Random(3))));
      await tester.pump();
      showReviveOffer(
        tester.element(find.byType(GameScreen)),
        variant: OfferVariant.progress,
        score: 880,
        bestScore: 1000,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('120 points to your best (1000)'), findsOne);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
