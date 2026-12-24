import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:blox/ads/ad_service.dart';
import 'package:blox/app/app_scope.dart';
import 'package:blox/audio/sound_service.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/l10n/l10n.dart';
import 'package:blox/main.dart';
import 'package:blox/services/cloud_save.dart';
import 'package:blox/services/connection.dart';
import 'package:blox/services/game_stats.dart';
import 'package:blox/services/pacing.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/services/progression.dart';
import 'package:blox/services/review_prompter.dart';
import 'package:blox/services/reward_offers.dart';
import 'package:blox/ui/dialogs.dart';
import 'package:blox/ui/home_screen.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n_test.dart' show useLocale;
import 'lifecycle_test.dart' show settle;
import 'popups_test.dart' show expectAllReachable;
import 'widget_test.dart' show gameApp, playUntilLost, setScreen;

class FakeSink implements StatsSink {
  FakeSink({this.opens = true, this.broken = false});
  final bool opens, broken;
  final allowed = <bool>[];
  final events = <(String, Map<String, Object>)>[];
  int crashes = 0;

  /// Everything keeps to Google's limits, or it would be dropped silently.
  void expectValid() {
    expect(events, isNotEmpty);
    expect({for (final (n, _) in events) n}.length, lessThan(100));
    expect(groups.length, lessThanOrEqualTo(25));
    for (final MapEntry(:key, :value) in groups.entries) {
      expect(key.length, lessThanOrEqualTo(24));
      expect(value.length, lessThanOrEqualTo(36));
    }
    for (final (name, facts) in events) {
      expect(name.length, lessThanOrEqualTo(40));
      expect(facts.length, lessThanOrEqualTo(25), reason: name);
      for (final e in facts.entries) {
        expect(e.key.length, lessThanOrEqualTo(40));
        expect(e.value, anyOf(isA<String>(), isA<num>()), reason: e.key);
        expect('${e.value}'.length, lessThanOrEqualTo(100), reason: e.key);
      }
    }
  }

  List<Map<String, Object>> of(String name) => [
    for (final (n, f) in events)
      if (n == name) f,
  ];

  @override
  Future<bool> open() async => opens;
  @override
  Future<void> allow(bool on) async {
    if (broken) throw StateError('no Google services');
    allowed.add(on);
  }

  @override
  Future<void> send(String name, Map<String, Object> facts) async {
    if (broken) throw StateError('no Google services');
    events.add((name, facts));
  }

  @override
  Future<void> crash(Object error, StackTrace? stack) async => crashes++;

  final groups = <String, String>{};
  @override
  Future<void> describe(String group, String value) async {
    if (broken) throw StateError('no Google services');
    groups[group] = value;
  }

  /// What the console says, or null without a connection.
  Map<String, String>? console = {};
  int asked = 0;
  @override
  Future<Map<String, String>> tests() async {
    asked++;
    return console ?? (throw StateError('no connection'));
  }
}

(GameStats, FakeSink, PlayerProfile) make({
  Map<String, Object>? stored,
  FakeSink? sink,
  Connection? connection,
  DateTime Function()? now,
}) {
  final p = PlayerProfile(
    MemoryStore({'terms': PlayerProfile.termsVersion, ...?stored}),
  );
  final s = sink ?? FakeSink();
  return (GameStats(p, sink: s, connection: connection, now: now), s, p);
}

(AppServices, FakeSink) services({
  Map<String, Object>? stored,
  SimulatedAdService? ads,
  Connection? connection,
  CloudStore? store,
}) {
  final (stats, sink, profile) = make(stored: stored, connection: connection);
  return (
    AppServices(
      profile: profile,
      offers: RewardOffers(
        ads: ads ?? SimulatedAdService(delay: Duration.zero),
        profile: profile,
        pacer: Pacer(random: Random(1)),
        stats: stats,
      ),
      sound: SilentSoundService(),
      review: NoReviewService(),
      cloud: CloudSave(profile, store: store, stats: stats),
    ),
    sink,
  );
}

void main() {
  group('who is asked', () {
    test('Europe: nothing is sent before a yes, then it all is', () async {
      final (stats, sink, _) = make();
      stats.spin(extra: false);
      await stats.start(Future.value(true));
      stats.dailyReward(1);
      stats.crash('x', null);
      expect(stats.shouldAsk, isTrue);
      expect(sink.allowed, [false]);
      expect(sink.events, isEmpty);
      expect(sink.crashes, 0);

      await stats.choose(true);
      expect(stats.shouldAsk, isFalse);
      expect(sink.allowed.last, isTrue);
      expect([for (final (n, _) in sink.events) n], ['spin', 'daily_reward']);
    });

    test('Europe: after a no nothing is ever sent, nor asked again', () async {
      final (stats, sink, profile) = make();
      await stats.start(Future.value(true));
      stats.spin(extra: false);
      await stats.choose(false);
      stats.spin(extra: false);
      expect(sink.events, isEmpty);
      // The next launch.
      final next = GameStats(profile, sink: sink);
      await next.start(Future.value(true));
      next.spin(extra: true);
      expect(next.shouldAsk, isFalse);
      expect(sink.allowed, everyElement(isFalse));
      expect(sink.events, isEmpty);
    });

    test('elsewhere it is on, with an off switch that lasts', () async {
      final (stats, sink, profile) = make();
      stats.spin(extra: false);
      await stats.start(Future.value(false));
      expect(stats.shouldAsk, isFalse);
      expect(stats.on, isTrue);
      expect(sink.events, hasLength(1));

      await stats.choose(false);
      stats.spin(extra: false);
      expect(sink.allowed, [true, false]);
      expect(sink.events, hasLength(1));

      final next = GameStats(profile, sink: sink);
      await next.start(Future.value(false));
      expect(next.on, isFalse);
    });

    test('nothing is sent while the answer is still open', () async {
      final (stats, sink, _) = make();
      final answer = Completer<bool?>();
      final started = stats.start(answer.future);
      await pumpEventQueue();
      stats.spin(extra: false);
      expect(sink.events, isEmpty);
      expect(sink.allowed, isEmpty);
      answer.complete(false);
      await started;
      expect(sink.events, hasLength(1));
    });

    test('offline, the rule known from last time stays', () async {
      final (stats, sink, _) = make(stored: {'statsMustAsk': true});
      await stats.start(Future.value(null));
      expect(stats.shouldAsk, isTrue);
      expect(sink.allowed, [false]);
      final (other, _, _) = make(stored: {'statsMustAsk': false});
      await other.start(Future.error('offline'));
      expect(other.on, isTrue);
    });

    test('a player who moves to Europe is asked', () async {
      final (stats, sink, _) = make(stored: {'statsMustAsk': false});
      await stats.start(Future.value(true));
      expect(sink.allowed, [true, false]);
      expect(stats.shouldAsk, isTrue);
    });

    test('the careful guess when Google cannot say', () {
      bool guess(String? c, int h) => GameStats.mayBeEurope(
        country: c,
        utcOffset: Duration(hours: h),
      );
      expect(guess('DE', 9), isTrue);
      expect(guess('IN', 1), isTrue);
      expect(guess('GB', 0), isTrue);
      expect(guess('US', -5), isFalse);
      expect(
        GameStats.mayBeEurope(
          country: 'IN',
          utcOffset: const Duration(hours: 5, minutes: 30),
        ),
        isFalse,
      );
    });
  });

  test('no Firebase, or a broken one, is never felt', () async {
    final (off, sink, _) = make(sink: FakeSink(opens: false));
    await off.start(Future.value(false));
    off.spin(extra: false);
    expect(off.available, isFalse);
    expect(off.shouldAsk, isFalse);
    expect(sink.events, isEmpty);

    final (bad, _, _) = make(sink: FakeSink(broken: true));
    await bad.start(Future.value(false));
    bad.spin(extra: false);
    bad.crash('x', null);
    await bad.choose(false);
    await bad.choose(true);
    await pumpEventQueue();
  });

  testWidgets('a Classic game with a revive tells its whole story', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final (app, sink) = services(
      stored: {
        'tutorialDone': true,
        'bestScore': 100,
        'gamesPlayed': 4,
        'statsMustAsk': false,
      },
    );
    await app.stats.start(Future.value(false));
    final game = GameState(random: Random(3));
    await tester.pumpWidget(gameApp(app, game));
    await tester.pump();
    expect(sink.of('game_start').single, containsPair('ad_before', 'none'));

    playUntilLost(game, Random(7));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watch ad & continue'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 3));
    final yes = sink.of('offer_answer').single;
    expect(yes['place'], 'revive');
    expect(yes['yes'], 1);
    expect(yes['pct'], isA<int>());
    expect(sink.of('reward_ad').single, containsPair('place', 'revive'));
    expect(sink.of('reward_ad').single, containsPair('finished', 1));

    if (!game.isGameOver) playUntilLost(game, Random(8));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    final end = sink.of('game_end').single;
    expect(end['mode'], 'classic');
    expect(end['how'], 'lost');
    expect(end['score'], game.score);
    expect(end['moves'], game.movesMade);
    expect(end['revived'], 1);
    expect(end['best_before'], 100);
    expect(end['new_best'], game.score > 100 ? 1 : 0);

    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(sink.of('game_start'), hasLength(2));
    expect(sink.of('game_start').last.keys, contains('pause_s'));
    sink.expectValid();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Europe: asked once, at home, after the first game', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    Future<(AppServices, FakeSink)> open(int games) async {
      final (app, sink) = services(
        stored: {
          'tutorialDone': true,
          'gamesPlayed': games,
          'dailyDay': Progression.dayKey(DateTime.now()),
        },
      );
      await app.stats.start(Future.value(true));
      await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
      await settle(tester);
      // Something changes at home, as after a game.
      await app.profile.addCoins(1);
      await settle(tester);
      return (app, sink);
    }

    await open(0);
    expect(find.text('Help make Blox! better?'), findsNothing);

    var (app, sink) = await open(1);
    expect(find.text('Help make Blox! better?'), findsOneWidget);
    expectAllReachable(tester, const Size(390, 844), 'question');
    await tester.tap(find.text("Yes, I'll help"));
    await settle(tester);
    expect(app.stats.on, isTrue);
    expect(sink.allowed.last, isTrue);
    await app.profile.addCoins(1);
    await settle(tester);
    expect(find.text('Help make Blox! better?'), findsNothing);

    // Closing it is a no.
    (app, sink) = await open(1);
    Navigator.of(tester.element(find.text('No thanks'))).pop();
    await settle(tester);
    expect(app.profile.statsChoice, isFalse);
    await app.profile.addCoins(1);
    await settle(tester);
    expect(find.text('Help make Blox! better?'), findsNothing);
    expect(sink.allowed, [false]);
    await tester.pumpWidget(const SizedBox());
  });

  // Accepting the terms covers the statistics: no switch, and an answer from the
  // time when there was one for everybody ('statsChoice') no longer counts.
  testWidgets('outside Europe there is no switch', (tester) async {
    setScreen(tester, const Size(390, 844));
    final (app, sink) = services(
      stored: {'tutorialDone': true, 'statsChoice': false},
    );
    await app.stats.start(Future.value(false));
    expect(app.stats.on, isTrue);
    expect(sink.allowed, [true]);
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    showSettings(tester.element(find.byType(HomeScreen)));
    await settle(tester);
    await tester.tap(find.text('Terms and privacy'));
    await settle(tester);
    expect(find.text('Terms and conditions'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.textContaining('tatistics'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  test('a no given in Europe also counts on a journey elsewhere', () async {
    final (stats, sink, p) = make(stored: {'statsMustAsk': true});
    await stats.start(Future.value(true));
    await stats.choose(false);
    final (away, there, _) = make(
      stored: {'statsMustAsk': true, 'statsAnswer': p.statsChoice!},
    );
    await away.start(Future.value(false));
    expect(away.mustAsk, isFalse);
    expect(away.on, isFalse);
    expect(away.optional, isTrue, reason: 'and can still be changed');
    expect(sink.events, isEmpty);
    expect(there.events, isEmpty);
  });

  // Taking a yes back must be as easy as giving it.
  for (final (where, europe, platform) in [
    ('Europe', true, TargetPlatform.android),
    ('iPhone', false, TargetPlatform.iOS),
  ]) {
    testWidgets('$where: the switch is right on the page', (tester) async {
      debugDefaultTargetPlatformOverride = platform;
      setScreen(tester, const Size(390, 844));
      final (app, sink) = services(
        stored: {'tutorialDone': true, 'statsAnswer': true},
      );
      await app.stats.start(Future.value(europe));
      await tester.pumpWidget(BloxApp(services: app));
      await settle(tester);
      showPrivacy(tester.element(find.byType(HomeScreen)), adOptions: true);
      await settle(tester);
      await tester.tap(find.byType(Switch));
      await settle(tester);
      expect(sink.allowed.last, isFalse);
      expect(app.stats.on, isFalse);
      await tester.pumpWidget(const SizedBox());
      debugDefaultTargetPlatformOverride = null;
    });
  }

  for (final MapEntry(key: lang) in {
    for (final l in L10n.supportedLocales) l.languageCode: l,
  }.entries) {
    testWidgets('new pop-ups fit small screens in $lang', (tester) async {
      useLocale(tester, Locale(lang));
      for (final window in const [Size(320, 568), Size(844, 390)]) {
        setScreen(tester, window);
        for (final (name, open) in [
          ('question', showStatsQuestion),
          ('free revive', showFreeRevive),
          (
            'near the best',
            (BuildContext c) => showReviveOffer(
              c,
              variant: OfferVariant.progress,
              score: 98765,
              bestScore: 123456,
            ),
          ),
          ('privacy', (BuildContext c) => showPrivacy(c, adOptions: true)),
          (
            'privacy in Europe',
            (BuildContext c) => showPrivacy(c, adOptions: true),
          ),
        ]) {
          final (app, _) = services(
            stored: {'tutorialDone': true, 'statsAnswer': true},
          );
          await app.stats.start(Future.value(name.endsWith('Europe')));
          await tester.pumpWidget(BloxApp(key: UniqueKey(), services: app));
          await settle(tester);
          open(tester.element(find.byType(HomeScreen)));
          await settle(tester);
          expectAllReachable(tester, window, '$name $lang $window');
          await tester.pumpWidget(const SizedBox());
        }
      }
    });
  }

  test('playing time leaves out a phone put aside, and is saved', () {
    final game = GameState(random: Random(1));
    game.played = const Duration(seconds: 90);
    final back = GameState.fromJson(game.toJson())!;
    expect(back.played, const Duration(seconds: 90));
    final old = game.toJson()
      ..remove('ms')
      ..remove('most')
      ..remove('big');
    expect(GameState.fromJson(old)!.played, Duration.zero);
  });

  test('statistics are off until the game allows them, never for ads', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    for (final flag in [
      'firebase_analytics_collection_enabled',
      'firebase_crashlytics_collection_enabled',
      'google_analytics_adid_collection_enabled',
      'google_analytics_default_allow_ad_personalization_signals',
    ]) {
      expect(
        RegExp('"$flag"\\s+android:value="false"').hasMatch(manifest),
        isTrue,
        reason: flag,
      );
    }
    // The website says what the app says.
    String words(String s) =>
        s.replaceAll('https://', '').replaceAll(RegExp(r'[#*_<>\s]+'), '');
    for (final (page, file) in [
      ('site/privacy.html', 'PRIVACY.md'),
      ('site/terms.html', 'TERMS.md'),
    ]) {
      expect(
        words(
          File(page)
              .readAsStringSync()
              .replaceAll(RegExp(r'^[\s\S]*<body>|</?[a-z][^>]*>'), ''),
        ),
        words(File(file).readAsStringSync()),
        reason: page,
      );
    }
  });
}
