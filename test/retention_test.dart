import 'dart:math';

import 'package:block_royale/game/game_state.dart';
import 'package:block_royale/services/player_profile.dart';
import 'package:block_royale/services/progression.dart';
import 'package:flutter_test/flutter_test.dart';

/// Plays a game with a simple greedy player; returns the moves survived.
int survive(GameState g, Random rnd) {
  var moves = 0;
  while (!g.isGameOver && moves < 400) {
    (int, int, int)? best;
    var bestLines = -1;
    for (var i = 0; i < GameState.traySize; i++) {
      for (var r = 0; r < 8; r++) {
        for (var c = 0; c < 8; c++) {
          if (!g.canPlace(i, r, c)) continue;
          final lines = g.board.linesIfPlaced(g.tray[i]!, r, c);
          if (lines > bestLines || (lines == bestLines && rnd.nextBool())) {
            bestLines = lines;
            best = (i, r, c);
          }
        }
      }
    }
    if (best == null) break;
    g.place(best.$1, best.$2, best.$3);
    moves++;
  }
  return moves;
}

void main() {
  group('Streak repair', () {
    int? claim(int? last, int streak, DateTime now) =>
        Progression.claimableStreakDay(
          lastClaimDay: last,
          streak: streak,
          now: now,
        );

    test('one missed day keeps the streak', () {
      expect(claim(20261218, 3, DateTime(2026, 12, 20)), 4);
      expect(claim(20261231, 5, DateTime(2027, 1, 2)), 6); // across a year
    });

    test('two missed days start again', () {
      expect(claim(20261217, 3, DateTime(2026, 12, 20)), 1);
    });
  });

  group('Journey win streak', () {
    test('replays neither raise nor reset it', () async {
      final p = PlayerProfile(MemoryStore());
      await p.completeLevel(1, 3);
      await p.completeLevel(2, 3);
      expect(p.journeyWinStreak, 2);
      await p.completeLevel(1, 3); // replay
      expect(p.journeyWinStreak, 2);
      await p.failLevel(1); // replay lost
      expect(p.journeyWinStreak, 2);
      await p.failLevel(3); // new level lost
      expect(p.journeyWinStreak, 0);
    });
  });

  group('Gentle dealer after poor games', () {
    test('assist rises after poor games and resets on a good one', () async {
      final p = PlayerProfile(MemoryStore({'bestScore': 1000}));
      expect(p.assistLevel, 0);
      await p.recordClassicResult(200);
      expect(p.assistLevel, 0);
      await p.recordClassicResult(300);
      expect(p.assistLevel, 1);
      await p.recordClassicResult(100);
      await p.recordClassicResult(100);
      expect(p.assistLevel, 2);
      await p.recordClassicResult(150);
      expect(p.assistLevel, 2, reason: 'capped');
      await p.recordClassicResult(800);
      expect(p.assistLevel, 0);
    });

    test('new players (no real best yet) get no assist', () async {
      final p = PlayerProfile(MemoryStore({'bestScore': 120}));
      for (var i = 0; i < 4; i++) {
        await p.recordClassicResult(10);
      }
      expect(p.assistLevel, 0);
    });

    test('assisted games last longer for the same player', () {
      double average(int assist) {
        var total = 0;
        for (var seed = 0; seed < 150; seed++) {
          final g = GameState(random: Random(seed))..assist = assist;
          g.newGame();
          total += survive(g, Random(seed + 1));
        }
        return total / 150;
      }

      final normal = average(0), helped = average(2);
      // ignore: avoid_print
      print('moves survived: normal $normal, assisted $helped');
      expect(helped, greaterThan(normal));
    });
  });
}
