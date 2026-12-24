import 'dart:math';

import 'package:blox/game/game_state.dart';
import 'package:blox/main.dart';
import 'package:blox/services/reward_offers.dart';
import 'package:blox/ui/dialogs.dart';
import 'package:blox/ui/game_theme.dart';
import 'package:blox/ui/home_screen.dart';
import 'package:blox/ui/journey_screen.dart';
import 'package:blox/ui/spin_wheel.dart';
import 'package:blox/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n_test.dart' show useLocale;
import 'lifecycle_test.dart' show settle;
import 'widget_test.dart' show gameApp, makeServices, playUntilLost, setScreen;

/// Every button on the pop-up in front can be seen and pressed.
void expectAllReachable(WidgetTester tester, Size window, String where) {
  final buttons = find.byWidgetPredicate(
    (w) => w is SoftButton || w is QuietButton,
  );
  final inFront = [
    for (final e in buttons.hitTestable().evaluate())
      tester.getRect(find.byWidget(e.widget)),
  ];
  expect(inFront, isNotEmpty, reason: '$where: no button can be pressed');
  final card = tester.getRect(find.byType(PopCard).last);
  expect(card.top, greaterThanOrEqualTo(0), reason: where);
  expect(card.bottom, lessThanOrEqualTo(window.height), reason: where);
  for (final e
      in find
          .descendant(of: find.byType(PopCard).last, matching: buttons)
          .evaluate()) {
    final r = tester.getRect(find.byWidget(e.widget));
    final label = switch (e.widget) {
      SoftButton b => b.label,
      QuietButton b => b.label,
      _ => '',
    };
    expect(
      r.top >= card.top && r.bottom <= card.bottom,
      isTrue,
      reason: '$where: "$label" at $r is outside the card $card',
    );
    expect(
      find.byWidget(e.widget).hitTestable(),
      findsOneWidget,
      reason: '$where: "$label" is covered',
    );
    expect(r.height, greaterThan(28), reason: '$where: "$label" is too small');
  }
}

void main() {
  // Phones on their side (split screen, foldables), small phones, and a PC
  // window pulled low.
  for (final window in const [
    Size(844, 390),
    Size(320, 568),
    Size(1000, 480),
  ]) {
    testWidgets('no pop-up hides a button at $window', (tester) async {
      setScreen(tester, window);
      final popups = <String, void Function(BuildContext)>{
        'daily reward': showDailyReward,
        'daily spin': showDailySpin,
        'goals': showGoals,
        'achievements': showAchievements,
        'settings': showSettings,
        'pause': showPauseMenu,
        'level': (c) => showLevelIntro(c, 9),
        'revive': (c) => showReviveOffer(
          c,
          variant: OfferVariant.progress,
          score: 950,
          bestScore: 1000,
        ),
      };
      for (final MapEntry(key: name, value: open) in popups.entries) {
        await tester.pumpWidget(
          BloxApp(services: makeServices(stored: {'tutorialDone': true})),
        );
        await settle(tester);
        open(tester.element(find.byType(HomeScreen)));
        await settle(tester);
        expectAllReachable(tester, window, '$name at $window');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('the result shows "Try again" at once at $window', (
      tester,
    ) async {
      setScreen(tester, window);
      final services = makeServices(
        stored: {'tutorialDone': true, 'bestScore': 1, 'gamesPlayed': 4},
      );
      final game = GameState(random: Random(3));
      await tester.pumpWidget(gameApp(services, game));
      await tester.pump();
      playUntilLost(game, Random(7));
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      if (find.text('No thanks').evaluate().isNotEmpty) {
        await tester.tap(find.text('No thanks'));
      }
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      expectAllReachable(tester, window, 'result at $window');
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('a long label takes the free room before it gets smaller', (
    tester,
  ) async {
    Future<(Rect button, Rect label)> show(String text) async {
      await tester.pumpWidget(
        gameApp(makeServices(), GameState(random: Random(1))),
      );
      await tester.pumpWidget(
        BloxApp(services: makeServices(stored: {'tutorialDone': true})),
      );
      await settle(tester);
      showSoftDialog<void>(
        tester.element(find.byType(HomeScreen)),
        name: 'x',
        (_) => DialogFrame(
          title: 'x',
          children: [
            SoftButton(
              label: text,
              kind: ButtonKind.reward,
              large: true,
              onPressed: () {},
            ),
          ],
        ),
      );
      await settle(tester);
      final button = find.widgetWithText(SoftButton, text);
      return (
        tester.getRect(button),
        tester.getRect(
          find.descendant(of: button, matching: find.byType(FittedBox)),
        ),
      );
    }

    setScreen(tester, const Size(390, 844));
    final (b1, short) = await show('Yes');
    expect(short.center.dx, closeTo(b1.center.dx, 0.5), reason: 'centred');
    final (b2, long) = await show('Watch a short ad and go on playing');
    expect(b2.right - long.right, lessThan(20), reason: 'uses the free end');
    expect(long.left - b2.left, greaterThan(40), reason: 'beside the picture');
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the letters follow the language the game speaks', (
    tester,
  ) async {
    useLocale(tester, const Locale('ru'));
    expect(GameFont.family, 'Nunito');
    useLocale(tester, const Locale('de'));
    expect(GameFont.family, 'Fredoka');
    // A phone set to Ukrainian first and Russian second plays in Russian.
    tester.platformDispatcher.localesTestValue = const [
      Locale('uk'),
      Locale('ru'),
    ];
    expect(GameFont.family, 'Nunito');
    tester.platformDispatcher.localesTestValue = const [
      Locale('uk'),
      Locale('en'),
      Locale('ru'),
    ];
    expect(GameFont.family, 'Fredoka');
  });
}
