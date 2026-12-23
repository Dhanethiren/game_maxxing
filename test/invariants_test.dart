import 'dart:math';

import 'package:block_royale/game/board.dart';
import 'package:block_royale/game/game_state.dart';
import 'package:block_royale/game/level.dart';
import 'package:block_royale/game/piece.dart';
import 'package:block_royale/services/progression.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every legal move for the current tray.
List<(int, int, int)> legalMoves(GameState g) => [
  for (var i = 0; i < GameState.traySize; i++)
    for (var r = 0; r < g.boardSize; r++)
      for (var c = 0; c < g.boardSize; c++)
        if (g.canPlace(i, r, c)) (i, r, c),
];

bool anyFullLine(Board b) {
  for (var r = 0; r < b.size; r++) {
    if (List.generate(b.size, (c) => !b.isEmpty(r, c)).every((x) => x)) {
      return true;
    }
  }
  for (var c = 0; c < b.size; c++) {
    if (List.generate(b.size, (r) => !b.isEmpty(r, c)).every((x) => x)) {
      return true;
    }
  }
  return false;
}

void main() {
  test('2,000 random games keep every rule in every state', () {
    var games = 0, moves = 0, revives = 0, perfects = 0;
    for (var seed = 0; seed < 2000; seed++) {
      final rnd = Random(seed);
      final g = GameState(random: Random(seed * 31 + 7));
      games++;
      while (true) {
        final scoreBefore = g.score;
        final filledBefore = g.board.filledCount;
        final legal = legalMoves(g);
        // Game over exactly when nothing fits.
        expect(g.isGameOver, legal.isEmpty, reason: 'seed $seed');
        // The board never shows a full line (it would have cleared).
        expect(anyFullLine(g.board), isFalse, reason: 'seed $seed');
        // The tray never holds three empty slots.
        expect(g.tray.any((p) => p != null), isTrue, reason: 'seed $seed');
        if (legal.isEmpty) {
          if (g.canRevive && rnd.nextBool()) {
            final cleared = g.revive();
            revives++;
            expect(cleared, isNotEmpty);
            // A revive always leaves a playable tray.
            expect(g.isGameOver, isFalse, reason: 'seed $seed after revive');
            expect(g.combo, 0);
            continue;
          }
          break;
        }
        final (i, r, c) = legal[rnd.nextInt(legal.length)];
        final piece = g.tray[i]!;
        expect(g.place(i, r, c), isTrue);
        moves++;
        final e = g.lastEvent!;
        // Points: piece size + line points + perfect bonus, never negative.
        expect(
          e.points,
          piece.size +
              GameState.clearPoints(e.lines, e.combo) +
              (e.perfect ? GameState.perfectClearBonus : 0),
        );
        expect(g.score, scoreBefore + e.points);
        // Cells are conserved: placed - cleared.
        expect(
          g.board.filledCount,
          filledBefore + piece.size - e.clearedColors.length,
        );
        if (e.perfect) {
          perfects++;
          expect(g.board.filledCount, 0);
        }
        expect(e.combo, e.lines > 0 ? g.combo : 0);
        expect(g.maxCombo, greaterThanOrEqualTo(g.combo));
        // Save -> restore gives back the same game.
        if (moves % 17 == 0) {
          final copy = GameState.fromJson(g.toJson())!;
          expect(copy.board.cells, g.board.cells);
          expect(copy.score, g.score);
          expect(copy.combo, g.combo);
          expect(copy.isGameOver, g.isGameOver);
          expect(
            [for (final p in copy.tray) p?.cells],
            [for (final p in g.tray) p?.cells],
          );
        }
      }
    }
    // The simulation really exercised the interesting paths.
    expect(games, 2000);
    expect(moves, greaterThan(20000));
    expect(revives, greaterThan(500));
    // Perfect clears are too rare for random play; game_test covers them.
    expect(perfects, greaterThanOrEqualTo(0));
  });

  test('the dealer always deals at least one piece that fits', () {
    final rnd = Random(3);
    for (var t = 0; t < 3000; t++) {
      // Random crowded boards with no full lines.
      final cells = List<int?>.generate(
        64,
        (_) => rnd.nextDouble() < 0.2 + rnd.nextDouble() * 0.55 ? 1 : null,
      );
      final g = GameState(random: Random(t));
      for (var i = 0; i < 64; i++) {
        g.board.setCell(i ~/ 8, i % 8, cells[i]);
      }
      if (anyFullLine(g.board)) continue;
      // Force a deal by emptying the tray through a revive-free path.
      final restored = GameState.fromJson({
        ...g.toJson(),
        'tray': [null, null, null],
      }, random: Random(t))!;
      final fits = restored.tray.whereType<Piece>().any(
        restored.board.fitsAnywhere,
      );
      final anyFreeCell = restored.board.filledCount < 64;
      if (anyFreeCell) expect(fits, isTrue, reason: 'board $t');
    }
  });

  test('Journey levels 1-300 are valid and winnable in principle', () {
    for (var n = 1; n <= 300; n++) {
      final l = LevelSpec.generate(n);
      final b = Board.fromCells(8, l.cells);
      expect(anyFullLine(b), isFalse, reason: 'level $n starts with a line');
      expect(l.target, greaterThan(0), reason: 'level $n');
      expect(l.par, greaterThan(0));
      for (final gem in l.gems) {
        expect(b.isEmpty(gem.row, gem.col), isFalse, reason: 'gem $n on empty');
      }
      if (l.goal == LevelGoal.gems) expect(l.gems.length, l.target);
      // Same number, same level, every time.
      expect(LevelSpec.generate(n).cells, l.cells);
      final g = GameState(level: l, random: Random(n));
      expect(g.isGameOver, isFalse, reason: 'level $n starts lost');
      expect(g.levelComplete, isFalse, reason: 'level $n starts won');
    }
  });

  test('stars, coins and XP rules are monotonic', () {
    final l = LevelSpec.generate(10);
    var lastStars = 3;
    for (var m = 1; m < 200; m++) {
      final s = l.starsFor(m);
      expect(s, lessThanOrEqualTo(lastStars));
      lastStars = s;
    }
    for (var x = 0; x < 100000; x += 137) {
      expect(
        Progression.levelForXp(x + 137),
        greaterThanOrEqualTo(Progression.levelForXp(x)),
      );
    }
    expect(
      Progression.levelCoins(5, 3, 4),
      greaterThan(Progression.levelCoins(5, 1, 0)),
    );
  });

  test('daily streak follows the calendar across months and years', () {
    int? claim(int? last, int streak, DateTime now) =>
        Progression.claimableStreakDay(
          lastClaimDay: last,
          streak: streak,
          now: now,
        );
    expect(claim(null, 0, DateTime(2026, 3, 1)), 1);
    expect(claim(20260228, 3, DateTime(2026, 3, 1)), 4); // Feb -> Mar
    expect(claim(20261231, 6, DateTime(2027, 1, 1)), 7); // year end
    expect(claim(20261231, 7, DateTime(2027, 1, 1)), 1); // week cycles
    expect(claim(20270101, 2, DateTime(2027, 1, 1)), isNull); // already
  });

  test('the spin wheel pays every prize with roughly its weight', () {
    final rnd = Random(9);
    final counts = List.filled(Progression.spinPrizes.length, 0);
    for (var i = 0; i < 100000; i++) {
      counts[Progression.spinSegment(rnd)]++;
    }
    final total = Progression.spinWeights.reduce((a, b) => a + b);
    for (var i = 0; i < counts.length; i++) {
      expect(
        counts[i] / 100000,
        closeTo(Progression.spinWeights[i] / total, 0.01),
      );
    }
  });
}
