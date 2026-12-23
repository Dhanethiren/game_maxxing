import 'dart:math';

import 'package:block_royale/game/game_state.dart';
import 'package:block_royale/game/level.dart';
import 'package:block_royale/main.dart';
import 'package:block_royale/services/reward_offers.dart';
import 'package:block_royale/ui/board_painter.dart';
import 'package:block_royale/ui/dialogs.dart';
import 'package:block_royale/ui/game_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show gameApp, makeServices, playUntilLost, setScreen;

/// Places the first tray piece that fits, through the rules (not the UI).
void playMove(GameState g) {
  for (var i = 0; i < GameState.traySize; i++) {
    for (var r = 0; r < g.boardSize; r++) {
      for (var c = 0; c < g.boardSize; c++) {
        if (g.place(i, r, c)) return;
      }
    }
  }
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 300));
  }
}

/// Starting, restarting, leaving, resuming and scoring: a player must never
/// lose something they earned, or be surprised.
void main() {
  testWidgets('the best score is saved during the game, not just at its end', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'bestScore': 40});
    final game = GameState(random: Random(3))..score = 38;
    await tester.pumpWidget(gameApp(services, game));
    await tester.pump();
    playMove(game);
    playMove(game);
    await settle(tester);
    expect(game.score, greaterThan(40));
    expect(services.profile.bestScore, game.score);
    expect(find.text('New best score!'), findsOneWidget);
  });

  testWidgets(
    '"new best" survives leaving, and is measured from the old best',
    (tester) async {
      setScreen(tester, const Size(390, 844));
      final services = makeServices(stored: {'bestScore': 40});
      final game = GameState(random: Random(3))..score = 60;
      await tester.pumpWidget(gameApp(services, game));
      await tester.pump();
      playMove(game);
      await tester.pumpWidget(const SizedBox());
      // Reopen the app and carry on until the game is lost.
      final saved = GameState.fromJson(services.profile.savedGame)!;
      playUntilLost(saved, Random(5));
      saved.revive();
      playUntilLost(saved, Random(6));
      await tester.pumpWidget(gameApp(services, saved));
      await settle(tester);
      await settle(tester);
      expect(find.text('New best score!'), findsWidgets);
      expect(services.profile.poorGames, 0);
      expect(services.profile.hasSavedGame, isFalse);
    },
  );

  testWidgets('Restart asks first, and Cancel keeps the game', (tester) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'bestScore': 9000});
    final game = GameState(random: Random(3));
    for (var i = 0; i < 6; i++) {
      playMove(game);
    }
    game.score = 500;
    await tester.pumpWidget(gameApp(services, game));
    await tester.pump();
    final coins = services.profile.coins;

    await tester.tap(find.byIcon(Icons.pause_rounded));
    await settle(tester);
    await tester.tap(find.text('Restart'));
    await settle(tester);
    expect(game.score, 500, reason: 'nothing is lost before saying yes');
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(game.score, 500);

    await tester.tap(find.byIcon(Icons.pause_rounded));
    await settle(tester);
    await tester.tap(find.text('Restart'));
    await settle(tester);
    await tester.tap(find.text('Restart'));
    await settle(tester);
    expect(game.score, 0);
    expect(game.movesMade, 0);
    expect(services.profile.coins, greaterThanOrEqualTo(coins + 20));
    expect(services.profile.xp, 500);
  });

  testWidgets('New game on the home screen asks before dropping a long game', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices();
    final game = GameState(random: Random(3));
    for (var i = 0; i < 6; i++) {
      playMove(game);
    }
    await services.profile.saveGame(game.toJson());
    await tester.pumpWidget(BlockRoyaleApp(services: services));
    await tester.pump();
    await tester.tap(find.text('New Classic game'));
    await settle(tester);
    expect(find.byType(GameScreen), findsNothing);
    expect(services.profile.hasSavedGame, isTrue);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.text('Continue Classic'), findsOneWidget);
  });

  testWidgets('leaving without a move leaves no "Continue" behind', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices();
    await tester.pumpWidget(BlockRoyaleApp(services: services));
    await tester.pump();
    await tester.tap(find.text('Classic'));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await settle(tester);
    await tester.tap(find.text('Home'));
    await settle(tester);
    expect(find.text('Classic'), findsOneWidget);
    expect(services.profile.hasSavedGame, isFalse);
  });

  testWidgets(
    'closing the app at "No more moves" does not undo the last move',
    (tester) async {
      setScreen(tester, const Size(390, 844));
      final services = makeServices();
      final game = GameState(random: Random(1));
      await tester.pumpWidget(gameApp(services, game));
      await tester.pump();
      playUntilLost(game, Random(7));
      await tester.pump(const Duration(milliseconds: 300));
      final saved = GameState.fromJson(services.profile.savedGame)!;
      expect(saved.isGameOver, isTrue);
      expect(saved.score, game.score);
      await settle(tester);
    },
  );

  testWidgets('opening the menu mid-drag puts the piece back', (tester) async {
    setScreen(tester, const Size(390, 844));
    final game = GameState(random: Random(3));
    await tester.pumpWidget(gameApp(makeServices(), game));
    await tester.pump();
    final slots = find.byWidgetPredicate(
      (w) => w is Listener && w.onPointerCancel != null && w.child is Center,
    );
    final board = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BoardPainter,
    );
    final g = await tester.startGesture(tester.getCenter(slots.at(0)));
    await g.moveTo(tester.getCenter(board) + const Offset(0, 60));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.pause_rounded), pointer: 9);
    await settle(tester);
    await g.up();
    await settle(tester);
    expect(game.movesMade, 0);
    expect(game.tray.every((p) => p != null), isTrue);
  });

  testWidgets('messages never block the pieces on a small phone', (
    tester,
  ) async {
    setScreen(tester, const Size(320, 480));
    final services = makeServices();
    final game = GameState(random: Random(3));
    await tester.pumpWidget(gameApp(services, game));
    await tester.pump();
    playMove(game); // first block: an achievement message
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('First steps'), findsOneWidget);
    final slots = find.byWidgetPredicate(
      (w) => w is Listener && w.onPointerCancel != null && w.child is Center,
    );
    final slot = tester.getRect(slots.at(1));
    final toast = tester.getRect(find.textContaining('First steps'));
    expect(slot.overlaps(toast), isTrue, reason: 'else this proves nothing');
    // Pick the piece up through the message and drop it on the board.
    final board = find.byWidgetPredicate(
      (w) => w is CustomPaint && w.painter is BoardPainter,
    );
    final hit = slot.intersect(toast).center;
    final g = await tester.startGesture(hit);
    await g.moveTo(tester.getCenter(board) + const Offset(0, 60));
    await tester.pump();
    await g.up();
    await settle(tester);
    expect(game.movesMade, 2);
    await settle(tester);
  });

  testWidgets('"So close!" is only said when it is true', (tester) async {
    setScreen(tester, const Size(390, 844));
    for (final (score, title) in [
      (120, 'Continue?'), // 12% of the best is not close
      (650, 'So close!'),
      (999, 'So close!'),
      (1000, 'Great run!'),
    ]) {
      final services = makeServices();
      await tester.pumpWidget(gameApp(services, GameState(random: Random(1))));
      await tester.pump();
      showReviveOffer(
        tester.element(find.byType(GameScreen)),
        variant: OfferVariant.progress,
        score: score,
        bestScore: 1000,
      );
      await settle(tester);
      expect(find.text(title), findsOneWidget, reason: '$score of 1000');
      expect(find.textContaining('100%'), findsNothing);
      await tester.tap(find.text('No thanks'));
      await settle(tester);
    }
  });

  group('Journey levels are kept when the player leaves', () {
    test('a level saves and restores exactly, gems included', () {
      final g = GameState(level: LevelSpec.generate(9), random: Random(2));
      for (var i = 0; i < 4; i++) {
        playMove(g);
      }
      final h = GameState.fromJson(g.toJson())!;
      expect(h.level!.number, 9);
      expect(h.gems, g.gems);
      expect(h.gemsCollected, g.gemsCollected);
      expect(h.board.cells, g.board.cells);
      expect(h.movesMade, 4);
      expect(h.goalProgress, g.goalProgress);
    });

    testWidgets('leaving and coming back continues the level', (tester) async {
      setScreen(tester, const Size(390, 844));
      final services = makeServices(stored: {'journeyLevel': 4});
      final half = GameState(level: LevelSpec.generate(4), random: Random(2));
      await tester.pumpWidget(gameApp(services, half));
      await tester.pump();
      playMove(half);
      playMove(half);
      await tester.pumpWidget(const SizedBox());

      await tester.pumpWidget(BlockRoyaleApp(services: services));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.map_rounded));
      await settle(tester);
      await tester.tap(find.text('Play level 4'));
      await settle(tester);
      final target = half.level!.target;
      expect(find.text('${half.score} / $target'), findsOneWidget);
    });
  });

  test('the combo counter runs out exactly when the combo does', () {
    final g = GameState(random: Random(4));
    expect(g.comboMovesLeft, 0);
    var checked = 0;
    for (var i = 0; i < 400 && !g.isGameOver; i++) {
      final left = g.comboMovesLeft, combo = g.combo;
      playMove(g);
      if (g.lastEvent!.lines > 0) {
        expect(g.combo, combo > 0 ? combo + 1 : 1);
        expect(g.comboMovesLeft, GameState.comboGraceMoves);
        checked++;
      } else if (combo > 0) {
        expect(g.comboMovesLeft, left - 1);
        expect(g.combo > 0, left > 1);
        checked++;
      }
    }
    expect(checked, greaterThan(3));
  });

  test('giving up a game over and over earns nothing', () async {
    final p = makeServices().profile;
    for (var i = 0; i < 20; i++) {
      await p.bankAbandonedGame(score: 9);
    }
    expect(p.coins, 0);
    expect(p.bestScore, 9);
  });
}
