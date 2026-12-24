import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:blox/ads/ad_policy.dart';
import 'package:blox/ads/ad_service.dart';
import 'package:blox/app/app_scope.dart';
import 'package:blox/audio/sound_service.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/game/level.dart';
import 'package:blox/main.dart';
import 'package:blox/services/pacing.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/services/progression.dart';
import 'package:blox/services/review_prompter.dart';
import 'package:blox/services/reward_offers.dart';
import 'package:blox/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show adButton, gameApp, playUntilLost, setScreen;

/// Every ad offer, played through the real screens: the wording a player saw
/// must learn from exactly one answer, and an offer nobody could take or see
/// must teach nothing.

AppServices services({
  Map<String, Object> stored = const {},
  bool ready = true,
  bool earns = true,
  int seed = 1,
}) {
  final profile = PlayerProfile(
    MemoryStore({
      'terms': PlayerProfile.termsVersion,
      'tutorialDone': true,
      ...stored,
    }),
  );
  return AppServices(
    profile: profile,
    offers: RewardOffers(
      ads: SimulatedAdService(delay: Duration.zero)
        ..ready = ready
        ..earns = earns,
      profile: profile,
      pacer: Pacer(random: Random(seed)),
      interstitialPolicy: const InterstitialPolicy(),
    ),
    sound: SilentSoundService(),
    review: NoReviewService(),
  );
}

SimulatedAdService adsOf(AppServices s) => s.offers.ads as SimulatedAdService;

/// What the model has learned, read back from the player's saved data:
/// "placement wording mood yes|no", one entry for each answer.
List<String> learned(AppServices s) {
  final state = s.profile.pacing;
  if (state == null) return [];
  final data = ByteData.sublistView(
    base64Url.decode(base64Url.normalize(state)),
  );
  return [
    for (final (p, placement) in OfferPlacement.values.indexed)
      for (final (v, variant) in OfferVariant.values.indexed)
        for (var mood = 0; mood < 4; mood++)
          for (final (k, answer) in ['yes', 'no'].indexed)
            for (
              var n =
                  (data.getUint16(7 + 4 * ((p * 3 + v) * 4 + mood) + 2 * k) /
                          256)
                      .round();
              n > 0;
              n--
            )
              '${placement.name} ${variant.name} $mood $answer',
  ];
}

Future<void> wait(WidgetTester t, [int halves = 8]) async {
  for (var i = 0; i < halves; i++) {
    await t.pump(const Duration(milliseconds: 500));
  }
}

GameState lost({int seed = 1, LevelSpec? level}) {
  final g = GameState(random: Random(seed), level: level);
  playUntilLost(g, Random(seed + 6));
  return g;
}

/// The revive pop-up's title for each wording. "Close" needs 60% of the best.
OfferVariant? shownRevive() {
  for (final (title, variant) in [
    ('Continue?', OfferVariant.quick),
    ('So close!', OfferVariant.progress),
    ('Great run!', OfferVariant.progress),
    ('Take a breath', OfferVariant.calm),
  ]) {
    if (find.text(title).evaluate().isNotEmpty) return variant;
  }
  return null;
}

void main() {
  group('"Watch an ad to continue"', () {
    testWidgets('each answer teaches the wording that was on the screen', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final seen = <OfferVariant>{};
      for (var seed = 0; seed < 12; seed++) {
        final yes = seed.isEven;
        final s = services(seed: seed, stored: {'bestScore': 1});
        final game = lost(seed: seed + 1);
        await tester.pumpWidget(gameApp(s, game));
        await wait(tester);
        final shown = shownRevive();
        expect(shown, isNotNull, reason: 'seed $seed');
        seen.add(shown!);
        expect(learned(s), isEmpty, reason: 'not answered yet');
        await tester.tap(yes ? adButton : find.text('No thanks'));
        await wait(tester);
        expect(learned(s), ['revive ${shown.name} 3 ${yes ? 'yes' : 'no'}']);
        expect(adsOf(s).rewardedShown, yes ? 1 : 0);
        expect(game.isGameOver, !yes);
        await tester.pumpWidget(const SizedBox());
      }
      expect(seen, OfferVariant.values.toSet());
    });

    testWidgets('far from the best, "So close!" is neither said nor taught', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      for (var seed = 0; seed < 10; seed++) {
        final s = services(seed: seed, stored: {'bestScore': 1000000});
        await tester.pumpWidget(gameApp(s, lost(seed: seed + 1)));
        await wait(tester);
        final shown = shownRevive();
        expect(shown, isNot(OfferVariant.progress));
        await tester.tap(find.text('No thanks'));
        await wait(tester);
        expect(learned(s), ['revive ${shown!.name} 2 no']);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('an ad closed too early still counts as a yes to the words, '
        'but not as a reward', (tester) async {
      setScreen(tester, const Size(390, 844));
      final s = services(earns: false, stored: {'bestScore': 1});
      final game = lost();
      await tester.pumpWidget(gameApp(s, game));
      await wait(tester);
      await tester.tap(adButton);
      await wait(tester);
      expect(learned(s).single, endsWith('yes'));
      expect(game.isGameOver, isTrue);
      expect(game.revivesUsed, 0);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('the back button is a "no", not a way to get stuck', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final s = services(stored: {'bestScore': 1});
      await tester.pumpWidget(gameApp(s, lost()));
      await wait(tester);
      expect(shownRevive(), isNotNull);
      await tester.binding.handlePopRoute();
      await wait(tester);
      expect(learned(s).single, endsWith('no'));
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('without an ad there is no offer and nothing to learn', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final s = services(ready: false, stored: {'bestScore': 1});
      await tester.pumpWidget(gameApp(s, lost()));
      await wait(tester);
      expect(shownRevive(), isNull);
      expect(find.text('Try again'), findsOneWidget);
      expect(adButton, findsNothing);
      await tester.tap(find.text('Try again'));
      await wait(tester);
      expect(learned(s), isEmpty);
    });

    testWidgets('in a Journey level the stakes are the goal, not the Classic '
        'best score', (tester) async {
      setScreen(tester, const Size(390, 844));
      for (final (goalDone, mood) in [(0.8, 3), (0.2, 2)]) {
        final base = GameState(level: LevelSpec.generate(1), random: Random(2));
        final target = base.level!.target;
        // A stuck board with part of the goal done.
        final json = {
          ...lost(level: LevelSpec.generate(40)).toJson(),
          'level': base.toJson()['level'],
          'score': (target * goalDone).round(),
        };
        final game = GameState.fromJson(json)!;
        expect(game.isGameOver, isTrue);
        expect(game.goalProgress, closeTo(goalDone, 0.02));
        // The Classic best says the opposite.
        final s = services(stored: {'bestScore': goalDone > 0.5 ? 1000000 : 1});
        await tester.pumpWidget(gameApp(s, game));
        await wait(tester);
        final shown = shownRevive();
        if (mood == 2) expect(shown, isNot(OfferVariant.progress));
        await tester.tap(find.text('No thanks'));
        await wait(tester);
        expect(learned(s), ['revive ${shown!.name} $mood no']);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('a player who never accepts is asked less, even when they '
        'never get near their best', (tester) async {
      final s = services(stored: {'bestScore': 1000000});
      final game = lost();
      var asked = 0;
      for (var i = 0; i < 90; i++) {
        if (!s.offers.shouldOfferRevive(game)) continue;
        if (i >= 30) asked++;
        final d = s.offers.decide(OfferPlacement.revive, game);
        await s.offers.recordAnswer(d, accepted: false);
      }
      expect(asked, 20, reason: 'one lost game in three');
    });
  });

  group('"Double your coins"', () {
    /// Opens the result panel of a lost game that can't be revived.
    Future<void> openResult(WidgetTester tester, AppServices s) async {
      final game = lost();
      game.revive();
      playUntilLost(game, Random(3));
      await tester.pumpWidget(gameApp(s, game));
      await wait(tester);
      expect(find.text('Try again'), findsOneWidget);
    }

    testWidgets('watching teaches one yes, and pays once', (tester) async {
      setScreen(tester, const Size(390, 844));
      final s = services(stored: {'bestScore': 1});
      await openResult(tester, s);
      final before = s.profile.coins;
      await tester.tap(adButton);
      await tester.tap(adButton, warnIfMissed: false);
      await wait(tester);
      expect(learned(s).single, startsWith('doubleCoins'));
      expect(learned(s).single, endsWith('yes'));
      expect(adsOf(s).rewardedShown, 1);
      expect(s.profile.coins, greaterThan(before));
      await tester.tap(find.text('Try again'));
      await wait(tester);
      expect(learned(s), hasLength(1), reason: 'answered once');
    });

    for (final leave in ['Try again', 'Home']) {
      testWidgets('leaving with "$leave" teaches one no', (tester) async {
        setScreen(tester, const Size(390, 844));
        final s = services(stored: {'bestScore': 1});
        await openResult(tester, s);
        expect(adButton, findsOneWidget);
        await tester.tap(find.text(leave));
        await wait(tester);
        expect(learned(s).single, startsWith('doubleCoins'));
        expect(learned(s).single, endsWith('no'));
      });
    }

    testWidgets('an offer that never appeared teaches nothing', (tester) async {
      setScreen(tester, const Size(390, 844));
      final s = services(ready: false, stored: {'bestScore': 1});
      await openResult(tester, s);
      expect(adButton, findsNothing);
      await tester.tap(find.text('Try again'));
      await wait(tester);
      expect(learned(s), isEmpty);
    });

    testWidgets('an ad that arrives late lights the button up', (tester) async {
      setScreen(tester, const Size(390, 844));
      final s = services(ready: false, stored: {'bestScore': 1});
      await openResult(tester, s);
      expect(adButton, findsNothing);
      adsOf(s).ready = true;
      await wait(tester, 1);
      expect(adButton, findsOneWidget);
      await tester.tap(find.text('Try again'));
      await wait(tester);
      expect(learned(s).single, endsWith('no'));
    });
  });

  group('"Double today\'s reward"', () {
    Future<void> openDaily(WidgetTester tester, AppServices s) async {
      await tester.pumpWidget(BloxApp(services: s));
      await tester.pump();
      await tester.tap(find.text('Daily'));
      await wait(tester, 3);
      expect(find.text('Daily reward'), findsOneWidget);
    }

    final claim = find.text('Claim ${Progression.dailyRewards.first}');

    testWidgets('taking the plain reward teaches one no', (tester) async {
      setScreen(tester, const Size(390, 844));
      final s = services();
      await openDaily(tester, s);
      await tester.tap(claim);
      await wait(tester);
      expect(learned(s).single, startsWith('dailyBonus'));
      expect(learned(s).single, endsWith('2 no'));
      expect(s.profile.coins, Progression.dailyRewards.first);
    });

    testWidgets('no ad: the button waits, and nothing is learned', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final s = services(ready: false);
      await openDaily(tester, s);
      await tester.tap(adButton, warnIfMissed: false);
      await wait(tester, 2);
      expect(adsOf(s).rewardedShown, 0);
      await tester.tap(claim);
      await wait(tester);
      expect(learned(s), isEmpty);
    });

    testWidgets('the button lights up when the first ad arrives', (
      tester,
    ) async {
      setScreen(tester, const Size(390, 844));
      final s = services(ready: false);
      await openDaily(tester, s);
      adsOf(s).ready = true;
      await wait(tester, 1);
      await tester.tap(adButton);
      await wait(tester);
      expect(learned(s).single, endsWith('2 yes'));
      expect(s.profile.coins, Progression.dailyRewards.first * 2);
    });
  });

  testWidgets('what was learned is still there after the app restarts', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final s = services(stored: {'bestScore': 1});
    await tester.pumpWidget(gameApp(s, lost()));
    await wait(tester);
    await tester.tap(adButton);
    await wait(tester);
    final before = learned(s);
    await tester.pumpWidget(const SizedBox());

    final again = RewardOffers(ads: SimulatedAdService(), profile: s.profile);
    final d = again.decide(OfferPlacement.doubleCoins);
    await again.recordAnswer(d, accepted: false);
    expect(learned(s), containsAll(before));
    expect(learned(s), hasLength(before.length + 1));
  });

  testWidgets('a prize is safe when the wheel is closed while it turns', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final s = services();
    await tester.pumpWidget(BloxApp(services: s));
    await tester.pump();
    await tester.tap(find.text('Spin'));
    await wait(tester, 2);
    var shown = 0;
    s.profile.addListener(() => shown = s.profile.coins);
    await tester.tap(find.widgetWithText(SoftButton, 'Spin'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(shown, 0, reason: 'the counter must not give the prize away');
    // The app is closed in the middle of the spin.
    await tester.pumpWidget(const SizedBox());
    expect(s.profile.coins, greaterThan(0));
    expect(s.profile.freeSpinAvailable, isFalse);
  });
}
