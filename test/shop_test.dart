import 'package:blox/ads/ad_service.dart';
import 'package:blox/main.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/ui/themes_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lifecycle_test.dart' show settle;
import 'widget_test.dart' show makeServices, setScreen;

void main() {
  testWidgets('a theme is bought once, only with enough coins', (tester) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'tutorialDone': true, 'coins': 640});
    final profile = services.profile;
    await tester.pumpWidget(BloxApp(services: services));
    await settle(tester);
    await tester.tap(find.text('Themes'));
    await settle(tester);

    await tester.tap(find.text('800'));
    await settle(tester);
    expect(profile.coins, 640, reason: 'too expensive: nothing happens');
    expect(profile.selectedTheme, 'dawn');

    await tester.tap(find.text('500'));
    await settle(tester);
    expect(profile.coins, 140);
    expect(profile.selectedTheme, 'forest');
    expect(find.text('500'), findsNothing);

    // Switching away and back costs nothing.
    await tester.tap(find.text('Use').first);
    await settle(tester);
    expect(profile.selectedTheme, 'dawn');
    expect(profile.ownedThemes, contains('forest'));
    expect(await profile.buyTheme('forest', 500), isTrue);
    expect(profile.coins, 140);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('five free-coin ads a day, one at a time', (tester) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'tutorialDone': true});
    final ads = services.offers.ads as SimulatedAdService;
    await tester.pumpWidget(BloxApp(services: services));
    await settle(tester);
    await tester.tap(find.text('Themes'));
    await settle(tester);

    const coins = '+${ThemesScreen.freeCoinsAmount}';
    const most = PlayerProfile.freeCoinAdsPerDay;
    for (var i = 1; i <= most; i++) {
      expect(find.textContaining('${most - i + 1} left today'), findsOneWidget);
      // An impatient double tap must not start a second ad.
      await tester.tap(find.text(coins));
      await tester.tap(find.text(coins));
      await settle(tester);
      expect(ads.rewardedShown, i);
      expect(services.profile.coins, i * ThemesScreen.freeCoinsAmount);
    }
    await tester.tap(find.text(coins));
    await settle(tester);
    expect(ads.rewardedShown, most, reason: 'enough for today');
    expect(find.textContaining('left today'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
