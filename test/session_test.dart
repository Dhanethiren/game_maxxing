import 'package:block_royale/ads/ad_policy.dart';
import 'package:block_royale/main.dart';
import 'package:block_royale/services/player_profile.dart';
import 'package:block_royale/ui/game_theme.dart';
import 'package:block_royale/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show makeServices, setScreen;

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
      await tester.pumpWidget(BlockRoyaleApp(services: services));
      await tester.pump(const Duration(seconds: 1));
      final claim = find.byIcon(Icons.play_circle_rounded);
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
        for (final b in [
          t.accent,
          const Color(0xFFE9B53F), // the "watch ad" buttons
        ]) {
          expect(contrast(onColor(b), b), greaterThan(3.9), reason: 'button');
          expect(
            contrast(readableOn(b, t.card), t.card),
            greaterThanOrEqualTo(4.5),
          );
        }
        // Blocks never melt into the empty board or into each other.
        double distance(Color a, Color b) =>
            (a.r - b.r).abs() + (a.g - b.g).abs() + (a.b - b.b).abs();
        final empty = Color.alphaBlend(t.emptyCell, t.backgroundTop);
        for (var i = 0; i < t.blocks.length; i++) {
          expect(distance(t.blocks[i], empty), greaterThan(0.25), reason: '$i');
          for (var j = 0; j < i; j++) {
            expect(
              distance(t.blocks[i], t.blocks[j]),
              greaterThan(0.2),
              reason: '$i and $j',
            );
          }
        }
      });
    }
  });
}
