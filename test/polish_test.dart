import 'dart:math';

import 'package:block_royale/ui/home_screen.dart';
import 'package:block_royale/ads/ad_policy.dart';
import 'package:block_royale/ads/ad_service.dart';
import 'package:block_royale/app/app_scope.dart';
import 'package:block_royale/audio/sound_service.dart';
import 'package:block_royale/game/game_state.dart';
import 'package:block_royale/main.dart';
import 'package:block_royale/services/player_profile.dart';
import 'package:block_royale/services/review_prompter.dart';
import 'package:block_royale/services/reward_offers.dart';
import 'package:block_royale/ui/board_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show gameApp, makeServices, playUntilLost, setScreen;

/// Regression tests for bugs found in the 1.8.0 polish pass.
void main() {
  Finder board() => find.byWidgetPredicate(
    (w) => w is CustomPaint && w.painter is BoardPainter,
  );

  /// Finger position that holds tray piece 0 over the middle of the board.
  Offset overBoard(WidgetTester tester) =>
      tester.getCenter(board()) + const Offset(0, 60);

  Offset traySlot(WidgetTester tester, int i) {
    final slots = find.byWidgetPredicate(
      (w) => w is Listener && w.onPointerCancel != null && w.child is Center,
    );
    return tester.getCenter(slots.at(i));
  }

  testWidgets('a touch taken away by the system does not place the piece', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final game = GameState(random: Random(3));
    await tester.pumpWidget(gameApp(makeServices(), game));
    await tester.pump();
    final g = await tester.startGesture(traySlot(tester, 0));
    await g.moveTo(overBoard(tester));
    await tester.pump();
    await g.cancel();
    await tester.pump();
    expect(game.movesMade, 0);
    expect(game.tray[0], isNotNull);

    // The same drag, let go normally, does place it.
    final h = await tester.startGesture(traySlot(tester, 0));
    await h.moveTo(overBoard(tester));
    await tester.pump();
    await h.up();
    await tester.pump(const Duration(seconds: 1));
    expect(game.movesMade, 1);
  });

  testWidgets('a second finger on the tray cannot drop the dragged piece', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final game = GameState(random: Random(3));
    await tester.pumpWidget(gameApp(makeServices(), game));
    await tester.pump();
    final first = await tester.startGesture(traySlot(tester, 0));
    await first.moveTo(overBoard(tester));
    await tester.pump();
    final second = await tester.startGesture(traySlot(tester, 0), pointer: 9);
    await second.up();
    await tester.pump();
    expect(game.movesMade, 0, reason: 'still held by the first finger');
    await first.up();
    await tester.pump(const Duration(seconds: 1));
    expect(game.movesMade, 1);
  });

  testWidgets('double tap on Home after a game never closes the home screen', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    // An established player with a full-screen ad due, which takes a moment to
    // open (as on a real phone).
    final profile = PlayerProfile(
      MemoryStore({
        'tutorialDone': true,
        'bestScore': 99999,
        'gamesPlayed': 10,
        'gamesSinceInterstitial': 5,
      }),
    );
    final ads = SimulatedAdService(delay: const Duration(milliseconds: 300));
    final services = AppServices(
      profile: profile,
      offers: RewardOffers(
        ads: ads,
        profile: profile,
        interstitialPolicy: const InterstitialPolicy(
          minSessionAge: Duration.zero,
        ),
      ),
      sound: SilentSoundService(),
      review: NoReviewService(),
    );
    await profile.claimDaily();
    final game = GameState(random: Random(1));
    playUntilLost(game, Random(7));
    game.revive(); // so no revive pop-up appears
    playUntilLost(game, Random(8));
    await services.profile.saveGame(game.toJson());
    await tester.pumpWidget(BlockRoyaleApp(services: services));
    await tester.pump();
    await tester.tap(find.text('Continue Classic'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    final home = find.text('Home');
    expect(home, findsOneWidget);
    await tester.tap(home);
    await tester.tap(home, warnIfMissed: false);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(ads.interstitialsShown, 1);
    expect(find.byType(GameLogo), findsOneWidget);
  });

  testWidgets('restarting from the pause menu keeps a new best score', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'bestScore': 10});
    final game = GameState(random: Random(3))..score = 500;
    await tester.pumpWidget(gameApp(services, game));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.pause_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();
    expect(game.score, 0);
    expect(services.profile.bestScore, 500);
  });

  testWidgets('starting a new game over a saved one keeps its best score', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'bestScore': 10});
    final game = GameState(random: Random(3))..score = 700;
    game.place(0, 0, 0);
    await services.profile.saveGame(game.toJson());
    await tester.pumpWidget(BlockRoyaleApp(services: services));
    await tester.pump();
    await tester.tap(find.text('New Classic game'));
    await tester.pump(const Duration(seconds: 1));
    expect(services.profile.bestScore, greaterThanOrEqualTo(700));
  });
}
