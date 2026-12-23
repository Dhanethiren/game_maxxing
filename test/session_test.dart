import 'dart:math';

import 'package:blox/ads/ad_policy.dart';
import 'package:blox/main.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/ui/game_theme.dart';
import 'package:blox/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show adButton, makeServices, setScreen;

void main() {
  group('Sessions end when the player is away for a while', () {
    test('a short break keeps the session, a long one starts a new one', () {
      final p = PlayerProfile(MemoryStore());
      final start = p.sessionStart;
      p.interstitialsThisSession = 4;
      p.onLeave(start.add(const Duration(minutes: 5)));
      expect(p.onReturn(start.add(const Duration(minutes: 15))), isFalse);
      expect(p.interstitialsThisSession, 4);
      expect(p.sessionStart, start);

      p.onLeave(start.add(const Duration(minutes: 20)));
      final nextDay = start.add(const Duration(days: 1));
      expect(p.onReturn(nextDay), isTrue);
      expect(p.interstitialsThisSession, 0, reason: 'ad limits start afresh');
      expect(p.sessionStart, nextDay);
      expect(p.onReturn(nextDay), isFalse, reason: 'resume without a pause');
    });

    testWidgets('coming back offers the daily reward again', (tester) async {
      setScreen(tester, const Size(390, 844));
      final services = makeServices(stored: {'gamesPlayed': 5});
      final p = services.profile;
      await tester.pumpWidget(BloxApp(services: services));
      await tester.pump(const Duration(seconds: 1));
      final claim = adButton;
      expect(claim, findsOneWidget);
      // Dismiss it unclaimed, then come back hours later.
      Navigator.of(tester.element(claim)).pop();
      await tester.pump(const Duration(seconds: 1));
      expect(claim, findsNothing);
      p.onLeave();
      p.onReturn(DateTime.now().add(const Duration(hours: 9)));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(claim, findsOneWidget);
    });
  });

  test('long sessions get at most one more interstitial per 10 minutes', () {
    final now = DateTime(2026, 12, 1, 20);
    bool show(int shown, int minutes) => const InterstitialPolicy().shouldShow(
      lifetimeGames: 50,
      gamesSinceLast: 5,
      lastInterstitialAt: now.subtract(const Duration(minutes: 9)),
      lastRewardedAt: null,
      shownThisSession: shown,
      sessionStart: now.subtract(Duration(minutes: minutes)),
      justSetNewBest: false,
      now: now,
    );
    expect(show(4, 30), isFalse);
    expect(show(4, 39), isFalse);
    expect(show(4, 40), isTrue);
    expect(show(5, 40), isFalse);
    expect(show(6, 60), isTrue);
    expect(show(7, 60), isFalse);
  });

  group('Every theme is easy to read for long sessions', () {
    for (final t in GameTheme.all) {
      test(t.name, () {
        for (final bg in [t.backgroundTop, t.backgroundBottom, t.card]) {
          expect(contrast(t.text, bg), greaterThan(7), reason: 'text');
          expect(contrast(t.textSoft, bg), greaterThan(4.5), reason: 'soft');
        }
        // Lettering on the three kinds of buttons.
        for (final (ink, face) in [
          (Colors.white, t.action),
          (readableOn(t.accent, t.card), t.card),
          (Signal.rewardInk, Signal.reward),
        ]) {
          expect(contrast(ink, face), greaterThanOrEqualTo(4.5));
        }
        // Blocks never melt into the empty board or into each other.
        for (var i = 0; i < t.blocks.length; i++) {
          final (l, a, b) = oklab(t.blocks[i]);
          final (el, ea, eb) = oklab(t.emptyCell);
          // Brightness alone already tells them apart (colour-blind players).
          expect((l - el).abs(), greaterThan(0.06), reason: '$i');
          final off = sqrt(pow(l - el, 2) + pow(a - ea, 2) + pow(b - eb, 2));
          expect(off, greaterThan(0.12), reason: '$i');
          for (var j = 0; j < i; j++) {
            final (l2, a2, b2) = oklab(t.blocks[j]);
            final apart = sqrt(
              pow(l - l2, 2) + pow(a - a2, 2) + pow(b - b2, 2),
            );
            expect(apart, greaterThan(0.055), reason: '$i and $j');
          }
        }
      });
    }
  });
}
