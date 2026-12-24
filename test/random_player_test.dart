import 'dart:math';

import 'package:blox/ui/home_screen.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/main.dart';
import 'package:blox/ui/board_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show makeServices, setScreen;

/// A player who does everything in random order through the real screens.
/// Whatever happens: no crash, no dead end, and nothing earned is ever lost.
void main() {
  for (final seed in [1, 2, 3, 4]) {
    testWidgets('random player $seed never loses anything', (tester) async {
      setScreen(tester, const Size(390, 844));
      final r = Random(seed);
      final services = makeServices();
      final p = services.profile;
      final done = <String, int>{};
      final board = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is BoardPainter,
      );
      final slots = find.byWidgetPredicate(
        (w) => w is Listener && w.onPointerCancel != null && w.child is Center,
      );
      Future<void> wait([int ms = 1200]) async {
        for (var t = 0; t < ms; t += 200) {
          await tester.pump(const Duration(milliseconds: 200));
        }
      }

      await tester.pumpWidget(BloxApp(services: services));
      await wait();
      var best = 0, coins = 0, xp = 0, level = 1, topSeen = 0, stuck = 0;

      Future<bool> tap(String text) async {
        final f = find.text(text);
        if (f.evaluate().isEmpty) return false;
        await tester.tap(f.last, warnIfMissed: false);
        done[text] = (done[text] ?? 0) + 1;
        await wait();
        return true;
      }

      for (var step = 0; step < 260; step++) {
        final roll = r.nextInt(100);
        var acted = false;
        if (find.text('Watch ad & continue').evaluate().isNotEmpty) {
          acted = await tap(roll < 50 ? 'Watch ad & continue' : 'No thanks');
        } else if (find.text('Cancel').evaluate().isNotEmpty) {
          acted = await tap(
            roll < 40
                ? 'Cancel'
                : find.text('Restart').evaluate().isNotEmpty
                ? 'Restart'
                : 'New Classic game',
          );
        } else if (find.text('Paused').evaluate().isNotEmpty) {
          acted = await tap(['Resume', 'Restart', 'Home'][roll % 3]);
        } else if (find.text('Next level').evaluate().isNotEmpty) {
          acted = await tap(roll < 70 ? 'Next level' : 'Map');
        } else if (find.text('Try again').evaluate().isNotEmpty) {
          acted =
              await tap(roll < 70 ? 'Try again' : 'Home') || await tap('Map');
        } else if (board.evaluate().isNotEmpty) {
          if (roll < 5) {
            await tester.tap(find.byIcon(Icons.pause_rounded));
            await wait(400);
            acted = true;
          } else if (roll < 8) {
            // The app is closed and opened again.
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(BloxApp(services: services));
            await wait();
            done['reopen'] = (done['reopen'] ?? 0) + 1;
            acted = true;
          } else {
            // Drag a piece to a place where it fits (or just anywhere).
            final painter =
                tester.widget<CustomPaint>(board).painter! as BoardPainter;
            final rect = tester.getRect(board);
            final cell = BoardPainter.cellSize(rect.width, 8);
            for (var tries = 0; tries < 12; tries++) {
              // The result can appear while the player is still dragging.
              if (slots.evaluate().isEmpty) {
                expect(
                  [
                    'Try again',
                    'Next level',
                  ].any((t) => find.text(t).evaluate().isNotEmpty),
                  isTrue,
                  reason: 'a board without blocks at step $step: $done',
                );
                break;
              }
              final before = painter.board.cells.join(',');
              final g = await tester.startGesture(
                tester.getCenter(slots.at(r.nextInt(3))),
              );
              final x = rect.left + r.nextDouble() * rect.width;
              final y = rect.top + r.nextDouble() * rect.height + 2 * cell;
              await g.moveTo(Offset(x, y));
              await tester.pump(const Duration(milliseconds: 20));
              r.nextInt(12) == 0 ? await g.cancel() : await g.up();
              await tester.pump(const Duration(milliseconds: 60));
              if (painter.board.cells.join(',') != before) {
                done['move'] = (done['move'] ?? 0) + 1;
                break;
              }
            }
            acted = true;
            await wait(200);
          }
        } else if (find.text('Journey').evaluate().isNotEmpty) {
          acted = roll < 70
              ? await tap('Play level ${p.journeyLevel}')
              : await _back(tester, wait);
        } else if (find.byType(GameLogo).evaluate().isNotEmpty) {
          if (find.textContaining('Claim').evaluate().isNotEmpty) {
            await tester.tap(find.textContaining('Claim').last);
            await wait();
            acted = true;
          } else if (roll < 30) {
            acted = await tap('Journey · Level ${p.journeyLevel}');
          } else if (roll < 45 && p.hasSavedGame) {
            acted = await tap('New Classic game');
          } else {
            acted = await tap(p.hasSavedGame ? 'Continue Classic' : 'Classic');
          }
        }
        if (!acted) await wait(600);
        stuck = acted ? 0 : stuck + 1;
        expect(stuck, lessThan(12), reason: 'dead end at step $step: $done');

        final saved = GameState.fromJson(p.savedGame);
        topSeen = max(topSeen, saved?.score ?? 0);
        expect(p.bestScore, greaterThanOrEqualTo(best), reason: 'best');
        expect(p.bestScore, greaterThanOrEqualTo(topSeen), reason: 'live best');
        expect(p.coins, greaterThanOrEqualTo(coins), reason: 'coins');
        expect(p.xp, greaterThanOrEqualTo(xp), reason: 'xp');
        expect(p.journeyLevel, greaterThanOrEqualTo(level), reason: 'level');
        if (saved != null) expect(saved.movesMade, greaterThan(0));
        best = p.bestScore;
        coins = p.coins;
        xp = p.xp;
        level = p.journeyLevel;
      }
      // ignore: avoid_print
      print('seed $seed: best $best, coins $coins, level $level, $done');
      expect(done['move'], greaterThan(60));
      await tester.pumpWidget(const SizedBox());
      await wait(6000);
    });
  }
}

Future<bool> _back(WidgetTester t, Future<void> Function([int]) wait) async {
  await t.tap(find.byIcon(Icons.arrow_back_rounded));
  await wait();
  return true;
}
