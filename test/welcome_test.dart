import 'package:blox/ads/ad_service.dart';
import 'package:blox/l10n/l10n.dart';
import 'package:blox/main.dart';
import 'package:blox/services/phone.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/ui/document_screen.dart';
import 'package:blox/ui/game_screen.dart';
import 'package:blox/ui/home_screen.dart';
import 'package:blox/ui/welcome_screen.dart';
import 'package:blox/ui/widgets.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'game_stats_test.dart' show services;
import 'l10n_test.dart' show useLocale;
import 'lifecycle_test.dart' show settle;
import 'popups_test.dart' show expectAllReachable;
import 'widget_test.dart' show setScreen;

class CountingAds extends SimulatedAdService {
  CountingAds() : super(delay: Duration.zero);
  int started = 0;

  @override
  Future<void> init({AgeGroup? age}) async {
    started++;
    this.age = age;
  }

  AgeGroup? age;
}

const phone = Size(390, 844);

/// Someone who never accepted anything.
const newcomer = {'terms': 0};

void main() {
  testWidgets('a new player accepts, and is in the first game with one tap', (
    tester,
  ) async {
    setScreen(tester, phone);
    final ads = CountingAds();
    final (app, sink) = services(stored: newcomer, ads: ads);
    await tester.pumpWidget(BloxApp(services: app));
    app.goOnline(); // as the start of the app does
    await settle(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.text('Classic'), findsNothing);

    // Nothing starts, nothing is sent or remembered before the yes.
    app.stats
      ..spin(extra: true)
      ..leave()
      ..back()
      ..crash('x', null);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(GameScreen), findsNothing);
    expect(app.profile.termsAccepted, isFalse);
    expect(ads.started, 0);
    expect(sink.allowed, isEmpty);

    await tester.tap(find.text('Accept'));
    await settle(tester);
    expect(find.byType(GameScreen), findsOneWidget);
    expect(app.profile.termsAccepted, isTrue);
    expect(ads.started, 1);
    expect(app.stats.on, isTrue);
    expect(sink.crashes, 0);
    expect(sink.of('spin'), isEmpty);
    expect(sink.of('app_left'), isEmpty);
    expect(
      sink.of('terms_accepted').single['version'],
      PlayerProfile.termsVersion,
    );
    expect(sink.of('game_start'), hasLength(1));
    sink.expectValid();

    // Home waits behind the game, and the first visit stays free of pop-ups.
    Navigator.of(tester.element(find.byType(GameScreen))).pop();
    await app.profile.onGameFinished();
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(PopCard), findsNothing);

    // Never asked again, and nothing starts twice.
    app.goOnline();
    await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
    await settle(tester);
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(ads.started, 1);
    await tester.pumpWidget(const SizedBox());
  });

  /// Taps Decline and returns what the game then asked of the phone.
  Future<List<String>> decline(WidgetTester tester) async {
    final asked = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        asked.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.tap(find.text('Decline'));
    await settle(tester);
    expect(find.text('Are you sure?'), findsOneWidget);
    return asked;
  }

  testWidgets('Decline leaves the game, and the next start asks again', (
    tester,
  ) async {
    setScreen(tester, phone);
    final ads = CountingAds();
    final (app, sink) = services(stored: newcomer, ads: ads);
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    final asked = await decline(tester);
    expect(asked, isNot(contains('SystemNavigator.pop')));
    await tester.tap(find.text('Exit game'));
    await settle(tester);
    expect(asked, contains('SystemNavigator.pop'));

    // Whatever happens now, no game, no ads and no statistics.
    app.goOnline();
    expect(app.profile.termsAccepted, isFalse);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byType(GameScreen), findsNothing);
    expect(ads.started, 0);
    expect(sink.allowed, isEmpty);
    expect(sink.events, isEmpty);
    await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
    await settle(tester);
    expect(find.text('Accept'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('declining new terms ends the statistics of the old ones', (
    tester,
  ) async {
    setScreen(tester, phone);
    final (app, sink) = services(
      stored: {'terms': PlayerProfile.termsVersion - 1, 'gamesPlayed': 12},
    );
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    final asked = await decline(tester);
    await tester.tap(find.text('Exit game'));
    await settle(tester);
    expect(sink.allowed, [false]);
    expect(sink.events, isEmpty);
    expect(asked, contains('SystemNavigator.pop'));

    // Back again and accepted: everything as usual.
    await tester.tap(find.text('Accept'));
    await settle(tester);
    expect(app.stats.on, isTrue);
    expect(sink.allowed, [false, true]);
    expect(sink.of('terms_accepted'), hasLength(1));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a slip of the thumb on Decline costs nothing', (tester) async {
    setScreen(tester, phone);
    final (app, _) = services(stored: newcomer);
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    final asked = await decline(tester);
    await tester.tap(find.text('Back'));
    await settle(tester);
    expect(find.text('Are you sure?'), findsNothing);
    expect(asked, isNot(contains('SystemNavigator.pop')));
    await tester.tap(find.text('Accept'));
    await settle(tester);
    expect(find.byType(GameScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('on iPhone, where apps may not close themselves', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    setScreen(tester, phone);
    final (app, _) = services(stored: newcomer);
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    await decline(tester);
    expect(find.text('Exit game'), findsNothing);
    expect(find.text('Back'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('after an update, players accept once and keep everything', (
    tester,
  ) async {
    setScreen(tester, phone);
    final (app, _) = services(
      stored: {
        'terms': PlayerProfile.termsVersion - 1,
        'gamesPlayed': 12,
        'bestScore': 3210,
        'tutorialDone': true,
      },
    );
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(find.byType(PopCard), findsOneWidget, reason: 'no daily reward yet');
    await tester.tap(find.text('Accept'));
    await settle(tester);
    // Home, not a new game.
    expect(find.byType(GameScreen), findsNothing);
    expect(find.text('3210'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Europe: accepting the terms is not a yes to statistics', (
    tester,
  ) async {
    setScreen(tester, phone);
    final (app, sink) = services(
      stored: newcomer,
      ads: CountingAds()..region = true,
    );
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    await tester.tap(find.text('Accept'));
    await settle(tester);
    expect(find.byType(GameScreen), findsOneWidget);
    expect(app.stats.on, isFalse);
    expect(sink.events, isEmpty);

    // Asked after the first game. A no still plays on.
    Navigator.of(tester.element(find.byType(GameScreen))).pop();
    await settle(tester);
    await app.profile.onGameFinished();
    await settle(tester);
    expect(find.text('Help make Blox! better?'), findsOneWidget);
    await tester.tap(find.text('No thanks'));
    await settle(tester);
    expect(sink.events, isEmpty);
    await tester.tap(find.text('Classic'));
    await settle(tester);
    expect(find.byType(GameScreen), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('both documents can be read before accepting', (tester) async {
    setScreen(tester, phone);
    final (app, _) = services(stored: newcomer);
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    for (final (link, inside) in [
      ('Terms and conditions', 'Please read these Terms and Conditions'),
      ('Privacy policy', 'This Privacy Policy describes'),
    ]) {
      await tester.runAsync(() async {
        await tester.tap(find.text(link));
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await settle(tester);
      expect(find.byType(DocumentScreen), findsOneWidget);
      expect(find.textContaining(inside), findsOneWidget);
      expect(find.textContaining('**'), findsNothing);
      Navigator.of(tester.element(find.byType(DocumentScreen))).pop();
      await settle(tester);
      expect(find.byType(WelcomeScreen), findsOneWidget);
    }
    expect(app.profile.termsAccepted, isFalse);
    await tester.pumpWidget(const SizedBox());
  });

  for (final locale in L10n.supportedLocales) {
    testWidgets('the start screen fits every window in $locale', (
      tester,
    ) async {
      // With the real fonts: the test font is much wider.
      await tester.runAsync(() async {
        for (final (family, files) in [
          ('Fredoka', ['Fredoka-Medium', 'Fredoka-Bold']),
          ('Nunito', ['Nunito-Bold', 'Nunito-Black']),
        ]) {
          final font = FontLoader(family);
          for (final f in files) {
            font.addFont(rootBundle.load('assets/fonts/$f.ttf'));
          }
          await font.load();
        }
      });
      useLocale(tester, locale);
      tester.platformDispatcher.textScaleFactorTestValue = 1.25;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      for (final window in const [
        Size(320, 568),
        Size(320, 493),
        phone,
        Size(844, 390),
        Size(800, 1280),
        Size(1280, 720),
      ]) {
        setScreen(tester, window);
        final (app, _) = services(stored: newcomer);
        await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
        await settle(tester);
        expectAllReachable(tester, window, 'start $locale $window');
        final logo = tester.getRect(find.byType(GameLogo));
        final card = tester.getRect(find.byType(PopCard));
        expect(logo.overlaps(card), isFalse, reason: '$locale $window');
        expect(logo.width, greaterThan(110), reason: '$locale $window');
        // Accept is the obvious choice, but nobody has to look for the other.
        final l = lookupL10n(locale);
        final yes = tester.getRect(find.widgetWithText(SoftButton, l.accept));
        final no = tester.getRect(find.widgetWithText(QuietButton, l.decline));
        expect(no.top, greaterThanOrEqualTo(yes.bottom));
        expect(no.height, greaterThan(28));
        await tester.tap(find.text(l.decline));
        await settle(tester);
        expect(find.text(l.exitGame), findsOneWidget);
        expectAllReachable(tester, window, 'decline $locale $window');
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
