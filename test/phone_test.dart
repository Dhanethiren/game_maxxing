import 'package:blox/ads/ad_service.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/main.dart';
import 'package:blox/services/phone.dart';
import 'package:blox/ui/home_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

import 'game_stats_test.dart' show services;
import 'lifecycle_test.dart' show settle;
import 'welcome_test.dart' show CountingAds;
import 'widget_test.dart' show gameApp, iconButton, setScreen;

/// Answers like Phone.kt does.
class FakePhone {
  FakePhone({this.law = true, this.shared = true, this.lower}) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('blox/phone'), _answer);
  }

  final bool law, shared;
  final int? lower;
  final asked = <String>[];
  final edges = <(int, int)>[];
  Object? trouble;

  /// Where the trouble starts, and how long the player thinks about sharing.
  String? troubleAt;
  Duration thinking = Duration.zero;

  Future<Object?> _answer(MethodCall call) async {
    asked.add(call.method);
    if (call.method == 'keepEdges') {
      final facts = call.arguments as Map;
      edges.add((facts['top'] as int, facts['bottom'] as int));
      return null;
    }
    if (trouble case final t? when (troubleAt ?? call.method) == call.method) {
      throw t;
    }
    if (call.method == 'ageShared') await Future<void>.delayed(thinking);
    return switch (call.method) {
      'ageLaw' => law,
      'ageShared' => shared,
      'ageLower' => lower,
      _ => null,
    };
  }
}

void main() {
  group('Age, only where the law makes every app ask', () {
    test('elsewhere the store is never asked about the player', () async {
      final phone = FakePhone(law: false, lower: 15);
      expect(await Phone.ageGroup(AgeGroup.teen), isNull);
      expect(phone.asked, ['ageLaw']);
    });

    test('the groups, and care where an age is missing', () async {
      for (final (shared, lower, group) in [
        (true, 0, AgeGroup.child),
        (true, 13, AgeGroup.teen),
        (true, 16, AgeGroup.teen),
        (true, 18, AgeGroup.adult),
        (true, null, AgeGroup.teen),
        (false, null, AgeGroup.teen),
      ]) {
        FakePhone(shared: shared, lower: lower);
        expect(await Phone.ageGroup(null), group, reason: '$shared $lower');
      }
    });

    test('without an answer the last one counts', () async {
      FakePhone().trouble = PlatformException(code: 'age');
      expect(await Phone.ageGroup(AgeGroup.child), AgeGroup.child);
      expect(await Phone.ageGroup(null), isNull);
    });

    test('trouble where an age is due means care, not none', () async {
      for (final at in ['ageShared', 'ageLower']) {
        FakePhone()
          ..trouble = PlatformException(code: 'age')
          ..troubleAt = at;
        expect(await Phone.ageGroup(null), AgeGroup.teen);
        expect(await Phone.ageGroup(AgeGroup.adult), AgeGroup.adult);
      }
    });

    testWidgets('the player may take a while to answer the store', (t) async {
      FakePhone(lower: 18).thinking = const Duration(seconds: 90);
      final age = Phone.ageGroup(null);
      await t.pump(const Duration(seconds: 90));
      expect(await age, AgeGroup.adult);

      FakePhone(lower: 18).thinking = const Duration(minutes: 10);
      final never = Phone.ageGroup(null);
      await t.pump(const Duration(minutes: 2));
      expect(await never, AgeGroup.teen);
      await t.pump(const Duration(minutes: 8));
    });

    test('ads suit the player', () {
      RequestConfiguration care(AgeGroup? age) => AdMobService.careFor(age);
      // The game is for everybody from 13: never ads for adults only.
      for (final age in [null, AgeGroup.adult, AgeGroup.teen]) {
        expect(care(age).maxAdContentRating, MaxAdContentRating.pg);
      }
      expect(care(AgeGroup.child).maxAdContentRating, MaxAdContentRating.g);
      expect(
        [null, ...AgeGroup.values].map((a) => care(a).ageRestrictedTreatment),
        [
          AgeRestrictedTreatment.unspecified,
          AgeRestrictedTreatment.child,
          AgeRestrictedTreatment.teen,
          AgeRestrictedTreatment.unspecified,
        ],
      );
    });

    test('nothing at all is counted about a child', () async {
      FakePhone(lower: 0);
      final ads = CountingAds();
      final (app, sink) = services(ads: ads);
      await app.goOnline();
      app.stats.spin(extra: false);
      await pumpEventQueue();
      expect(ads.age, AgeGroup.child);
      expect(app.stats.on, isFalse);
      expect(app.stats.available, isFalse);
      expect(sink.allowed, [false], reason: 'also not from earlier days');
      expect(sink.events, isEmpty);
      expect(sink.asked, 0);
    });

    test('a teenager plays as usual, with other ads', () async {
      FakePhone(lower: 13);
      final ads = CountingAds();
      final (app, sink) = services(ads: ads);
      await app.goOnline();
      app.stats.spin(extra: false);
      await pumpEventQueue();
      expect(ads.age, AgeGroup.teen);
      expect(app.profile.ageGroup, AgeGroup.teen);
      expect(sink.of('spin'), hasLength(1));
      // The answer is for the player's protection only.
      expect('${sink.events} ${sink.groups}', isNot(contains('teen')));
    });

    test('moved to a place without such a law: forgotten', () async {
      FakePhone(law: false);
      final (app, sink) = services(stored: {'ageGroup': 'child'});
      await app.goOnline();
      expect(app.profile.ageGroup, isNull);
      expect(sink.allowed, [true]);
    });
  });

  testWidgets('no "back" swipe where blocks are picked up', (tester) async {
    setScreen(tester, const Size(390, 844));
    final phone = FakePhone();
    final game = GameState();
    final (app, _) = services(stored: {'tutorialDone': true});
    await tester.pumpWidget(gameApp(app, game));
    await settle(tester);
    final (top, bottom) = phone.edges.last;
    final real = tester.view.devicePixelRatio;
    // The whole tray, but not more than the 200 dp Android allows.
    expect((bottom - top) / real, inInclusiveRange(60, 200));
    for (final x in [40.0, 195.0, 350.0]) {
      final size = game.tray.nonNulls.length;
      final finger = await tester.startGesture(
        Offset(x, (top + bottom) / 2 / real),
      );
      await tester.pump(const Duration(milliseconds: 200));
      await finger.cancel();
      await settle(tester);
      expect(game.tray.nonNulls.length, size);
    }
    // Told once, not at every frame, and given back at the end.
    expect(phone.edges.length, lessThanOrEqualTo(2));
    await tester.pumpWidget(const SizedBox());
    expect(phone.edges.last, (0, 0));
  });

  testWidgets('the next screen keeps the sides it has claimed', (tester) async {
    final phone = FakePhone();
    final first = Object(), second = Object();
    Phone.keepEdges(first, 10, 20);
    Phone.keepEdges(second, 30, 40);
    Phone.freeEdges(first);
    await tester.pump();
    expect(phone.edges, [(10, 20), (30, 40)]);
    Phone.freeEdges(second);
    await tester.pump();
    expect(phone.edges.last, (0, 0));
  });

  // Many people press a button longer than half a second.
  testWidgets('every button also works when it is held', (tester) async {
    setScreen(tester, const Size(390, 844));
    Future<void> hold(Finder button) async {
      final finger = await tester.startGesture(tester.getCenter(button));
      await tester.pump(const Duration(seconds: 1));
      await finger.up();
      await settle(tester);
    }

    final (app, _) = services(stored: {'tutorialDone': true});
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    await hold(iconButton('Settings'));
    expect(find.text('Done'), findsOneWidget);
    await hold(find.text('Done'));
    expect(find.text('Done'), findsNothing);
    await hold(find.text('Themes'));
    await hold(iconButton('Back'));
    expect(find.byType(HomeScreen), findsOneWidget);
    await hold(find.text('Classic'));
    await hold(iconButton('Pause'));
    expect(find.text('Paused'), findsOneWidget);
    await hold(find.text('Resume'));
    expect(find.text('Paused'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a phone without answers starts as always', (tester) async {
    setScreen(tester, const Size(390, 844));
    final (app, sink) = services(stored: {'tutorialDone': true});
    await tester.pumpWidget(BloxApp(services: app));
    await app.goOnline();
    await settle(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(sink.allowed, [true]);
    await tester.pumpWidget(const SizedBox());
  });
}
