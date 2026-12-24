import 'dart:math';

import 'package:blox/game/game_state.dart';
import 'package:blox/l10n/l10n.dart';
import 'package:blox/main.dart';
import 'package:blox/ui/dialogs.dart';
import 'package:blox/ui/game_screen.dart';
import 'package:blox/ui/home_screen.dart';
import 'package:blox/ui/welcome_screen.dart';
import 'package:blox/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'cloud_save_test.dart' show FakeCloud, FakeGoogle, Phone, playALot;
import 'game_stats_test.dart' show services;
import 'l10n_test.dart' show useLocale;
import 'lifecycle_test.dart' show settle;
import 'popups_test.dart' show expectAllReachable;
import 'widget_test.dart' show setScreen;

const phone = Size(390, 844);
const save = 'Save your progress',
    done = 'Progress saved',
    back = 'Welcome back!';

/// What the player sees of the saved progress.
void main() {
  Future<void> openSettings(WidgetTester tester) async {
    showSettings(tester.element(find.byType(HomeScreen)));
    await settle(tester);
  }

  Future<void> closePopups(WidgetTester tester) async {
    final home = tester.element(find.byType(HomeScreen));
    Navigator.of(home).popUntil((r) => r.isFirst);
    await settle(tester);
  }

  testWidgets('the settings offer it, connect, and say when it is done', (
    tester,
  ) async {
    setScreen(tester, phone);
    final google = FakeGoogle();
    final (app, sink) = services(
      stored: {'tutorialDone': true, 'gamesPlayed': 1, 'coins': 40},
      store: FakeCloud(google, 'a')..connected = false,
    );
    await tester.pumpWidget(BloxApp(services: app));
    app.goOnline();
    await settle(tester);
    await openSettings(tester);
    expect(google.saves, isEmpty, reason: 'not before the player says so');
    await tester.tap(find.text(save));
    await settle(tester);
    expect(find.textContaining('Google Play Games'), findsOneWidget);
    await tester.tap(find.text('Connect'));
    await settle(tester);
    expect(google.saves, hasLength(1));
    expect(find.text(done), findsWidgets);
    expect(find.textContaining('same Google account'), findsOneWidget);
    await tester.tap(find.text('Done').last);
    await settle(tester);
    expect(find.text(save), findsNothing);
    expect(find.text(done), findsOneWidget);
    expect([for (final e in sink.of('cloud')) e['step']], ['yes']);
    sink.expectValid();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a failed try is said kindly and can be repeated', (
    tester,
  ) async {
    setScreen(tester, phone);
    final cloud = FakeCloud(FakeGoogle(), 'a')
      ..connected = false
      ..says = false;
    final (app, sink) = services(
      stored: {'tutorialDone': true, 'gamesPlayed': 1},
      store: cloud,
    );
    await tester.pumpWidget(BloxApp(services: app));
    app.goOnline();
    await settle(tester);
    showSaveProgress(tester.element(find.byType(HomeScreen)));
    await settle(tester);
    await tester.tap(find.text('Connect'));
    await settle(tester);
    expect(find.textContaining("didn't work"), findsOneWidget);
    cloud.says = true;
    await tester.tap(find.text('Connect'));
    await settle(tester);
    expect(find.text(done), findsOneWidget);
    expect([for (final e in sink.of('cloud')) e['step']], ['failed', 'yes']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('without a Play Games ID nothing of it is shown', (tester) async {
    setScreen(tester, phone);
    for (final store in [null, FakeCloud(FakeGoogle(), 'a')..setUp = false]) {
      final (app, _) = services(
        stored: {'tutorialDone': true, 'gamesPlayed': 30},
        store: store,
      );
      await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
      app.goOnline();
      await settle(tester);
      await closePopups(tester); // the daily reward
      expect(find.text(save), findsNothing);
      await openSettings(tester);
      expect(find.text(save), findsNothing);
      expect(find.text(done), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a reminder after a game, once there is something to lose', (
    tester,
  ) async {
    setScreen(tester, phone);
    final (app, sink) = services(
      stored: {'tutorialDone': true, 'gamesPlayed': 2},
      store: FakeCloud(FakeGoogle(), 'a')..connected = false,
    );
    await tester.pumpWidget(BloxApp(services: app));
    app.goOnline();
    await settle(tester);
    await closePopups(tester); // the daily reward
    expect(find.text(save), findsNothing);

    Future<void> playOneGame() async {
      await tester.tap(find.text('Classic'));
      await settle(tester);
      expect(find.byType(GameScreen), findsOneWidget);
      await app.profile.onGameFinished();
      await settle(tester);
      expect(find.byType(PopCard), findsNothing, reason: 'never in a game');
      Navigator.of(tester.element(find.byType(GameScreen))).pop();
      await settle(tester);
    }

    await playOneGame();
    expect(find.text(save), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await settle(tester);
    expect(find.text(save), findsNothing);
    await playOneGame();
    expect(find.text(save), findsNothing, reason: 'a no is a no');
    expect([for (final e in sink.of('cloud')) e['step']], ['asked', 'no']);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a new phone says "Welcome back!" and goes on', (tester) async {
    setScreen(tester, phone);
    final google = FakeGoogle();
    final old = Phone(google, 'old');
    await tester.pump();
    await playALot(old.profile);
    await old.sync();
    final (app, sink) = services(
      stored: {'terms': 0},
      store: FakeCloud(google, 'new'),
    );
    await tester.pumpWidget(BloxApp(services: app));
    app.goOnline();
    await settle(tester);
    // Nothing is even looked at before the terms are accepted.
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(app.profile.bestScore, 0);
    await tester.tap(find.text('Accept'));
    await settle(tester);

    // Not a first game for somebody who has 4200 points already.
    expect(find.text(back), findsOneWidget);
    expect(find.byType(GameScreen), findsNothing);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(find.text('4200'), findsOneWidget);
    expect(app.profile.journeyLevel, 7);
    expect([for (final e in sink.of('cloud')) e['step']], ['ready', 'loaded']);
    sink.expectValid();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a game that went on elsewhere is not played twice', (
    tester,
  ) async {
    setScreen(tester, phone);
    final google = FakeGoogle();
    final here = FakeCloud(google, 'here');
    final (app, _) = services(
      stored: {'tutorialDone': true, 'gamesPlayed': 1},
      store: here,
    );
    await tester.pumpWidget(BloxApp(services: app));
    app.goOnline();
    await settle(tester);
    await closePopups(tester); // the daily reward
    final game = GameState(random: Random(1))..score = 100;
    await app.profile.saveGame(game.toJson());
    await tester.tap(find.text('Classic'));
    await settle(tester);
    expect(find.byType(GameScreen), findsOneWidget);
    await app.cloud.sync(always: true);
    await settle(tester);
    expect(find.byType(GameScreen), findsOneWidget);

    // The same game on another phone, further on.
    final other = Phone(google, 'there');
    await tester.pump();
    game.score = 900;
    await other.profile.saveGame(game.toJson());
    await other.sync();

    // The player takes this phone again.
    await app.cloud.sync(always: true);
    await settle(tester);
    expect(find.byType(GameScreen), findsNothing);
    expect(find.text(back), findsOneWidget);
    await tester.tap(find.text('OK'));
    await settle(tester);
    expect(app.profile.savedGame!['score'], 900);
    await tester.tap(find.text('Continue Classic'));
    await settle(tester);
    expect(find.text('900'), findsWidgets);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('its pop-ups fit every language and window', (tester) async {
    for (final locale in L10n.supportedLocales) {
      useLocale(tester, locale);
      final l = lookupL10n(locale);
      for (final window in const [Size(320, 568), Size(844, 390)]) {
        setScreen(tester, window);
        final (app, _) = services(
          stored: {'tutorialDone': true, 'gamesPlayed': 1, 'dailyDay': 1},
          store: FakeCloud(FakeGoogle(), 'a')
            ..connected = false
            ..says = false,
        );
        await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
        app.goOnline();
        await settle(tester);
        await closePopups(tester);
        final home = tester.element(find.byType(HomeScreen));
        for (final (name, open) in [
          ('settings', showSettings),
          ('welcome back', showWelcomeBack),
          ('save', showSaveProgress),
        ]) {
          open(home);
          await settle(tester);
          expectAllReachable(tester, window, '$name $locale $window');
          if (name == 'save') {
            await tester.tap(find.text(l.connect));
            await settle(tester);
            expect(find.text(l.connectFailed), findsOneWidget);
            expectAllReachable(tester, window, 'failed $locale $window');
          }
          await closePopups(tester);
        }
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
