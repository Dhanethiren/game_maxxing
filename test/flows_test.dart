import 'package:block_cubs/ads/ad_service.dart';
import 'package:block_cubs/main.dart';
import 'package:block_cubs/services/progression.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'widget_test.dart' show makeServices, setScreen;

void main() {
  testWidgets('double tap on "watch ad" in the daily reward pays the doubled '
      'reward once', (tester) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices();
    final ads = services.offers.ads as SimulatedAdService;
    await tester.pumpWidget(BlockCubsApp(services: services));
    await tester.pump();
    await tester.tap(find.text('Daily'));
    await tester.pump(const Duration(seconds: 1));

    final watch = find.byIcon(Icons.play_circle_outline_rounded);
    expect(watch, findsOneWidget);
    await tester.tap(watch);
    await tester.tap(watch, warnIfMissed: false);
    // The home logo animates forever, so pump fixed steps (the ad takes 0 s).
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }

    expect(ads.rewardedShown, 1);
    expect(services.profile.coins, Progression.dailyRewards.first * 2);
    expect(services.profile.claimableDailyDay(), isNull);
  });
}
