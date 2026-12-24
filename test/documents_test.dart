import 'dart:io';

import 'package:blox/main.dart';
import 'package:blox/ui/document_screen.dart';
import 'package:blox/ui/home_screen.dart';
import 'package:blox/ui/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'game_stats_test.dart' show services;
import 'lifecycle_test.dart' show settle;
import 'widget_test.dart' show setScreen;

/// The terms and the privacy policy protect the players and us only as long as
/// they say what the game really does (docs/LEGAL.md).
void main() {
  // Texts that an earlier test has loaded would never arrive in the next one.
  setUp(rootBundle.clear);

  final terms = File('TERMS.md').readAsStringSync();
  final policy = File('PRIVACY.md').readAsStringSync();
  String flat(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

  test('sections are numbered, and references lead somewhere', () {
    for (final text in [terms, policy]) {
      final numbers = [
        for (final m in RegExp(
          r'^## (\d+)\. ',
          multiLine: true,
        ).allMatches(text))
          int.parse(m[1]!),
      ];
      expect(numbers, [for (var i = 1; i <= numbers.length; i++) i]);
      expect(
        '\n## '.allMatches(text).length,
        numbers.length,
        reason: 'every section has a number',
      );
      for (final m in RegExp(r'[Ss]ections? (\d+)').allMatches(flat(text))) {
        expect(int.parse(m[1]!), lessThanOrEqualTo(numbers.length));
      }
    }
    // These are quoted by number elsewhere in the text.
    for (final heading in [
      '3. Licence',
      '5. Content, coins and rewards',
      '12. Intellectual property',
      '14. No warranties',
      '15. Limitation of liability',
      '16. Your responsibility',
      '18. Questions, complaints and disputes',
      '21. General provisions',
    ]) {
      expect(terms, contains('\n## $heading\n'));
    }
    for (final heading in [
      '2. How information is collected',
      '3. Purposes',
      '5. Advertising and your choices',
      '13. Contact',
    ]) {
      expect(policy, contains('\n## $heading\n'));
    }
  });

  test('every paragraph of the terms has its number', () {
    var section = 0, paragraph = 0;
    final numbers = <String>[];
    for (final block in terms.split(RegExp(r'\n\n+'))) {
      if (block.startsWith('## ')) {
        section++;
        paragraph = 0;
      } else if (section > 0 && !block.startsWith(RegExp(r'[#*]+ '))) {
        paragraph++;
        expect(block, startsWith('$section.$paragraph '));
        numbers.add('$section.$paragraph');
      }
    }
    expect(numbers.length, greaterThan(50));
    expect(flat(terms), contains('Sections 14, 15, 16 and 18.2 apply'));
    expect(flat(terms), contains('18.2 To the fullest extent permitted'));
  });

  test('the policy names every service that is built in', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final MapEntry(key: package, value: name) in {
      'google_mobile_ads': 'Google AdMob',
      'firebase_analytics': 'Google Analytics for Firebase',
      'firebase_crashlytics': 'Firebase Crashlytics',
      'firebase_remote_config': 'Firebase Remote Config',
      'in_app_review': 'ratings',
    }.entries) {
      expect(pubspec, contains('\n  $package:'));
      expect(flat(policy), contains(name));
    }
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('play-services-games'));
    expect(policy, contains('Google Play Games services'));
    expect(gradle, contains('age-signals'));
    expect(policy, contains('**Age range.**'));
  });

  test('both texts say plainly that information is used', () {
    for (final fact in [
      'moves and their timing',
      'advertising identifier of the device',
      'you are asked separately',
    ]) {
      expect(flat(terms), contains(fact));
    }
    for (final fact in [
      'moves and their timing',
      'advertising identifier of the device',
      'the income resulting from them',
      'groups of players selected at random',
      'after 14 months at the latest',
      'uninstalling it',
      'You can play without agreeing',
    ]) {
      expect(flat(policy), contains(fact));
    }
  });

  // Like the pages of other studios: no colours, cards or fonts of the game.
  testWidgets('the pages are plain with every theme', (tester) async {
    for (final (theme, size) in [
      ('dawn', const Size(390, 844)),
      ('night', const Size(320, 568)),
      ('ocean', const Size(1024, 1366)),
    ]) {
      setScreen(tester, size);
      final (app, _) = services(stored: {'tutorialDone': true, 'theme': theme});
      await tester.pumpWidget(BloxApp(services: app));
      await settle(tester);
      expect(app.theme.id, theme);
      for (final show in [showTerms, showPolicy]) {
        await tester.runAsync(() async {
          show(tester.element(find.byType(HomeScreen)));
          await Future<void>.delayed(const Duration(milliseconds: 200));
        });
        await settle(tester);
        final page = find.byType(DocumentScreen);
        Finder on(Type type) =>
            find.descendant(of: page, matching: find.byType(type));
        final paper = tester.widget<Material>(on(Material).first);
        expect(paper.color, Colors.white);
        expect(on(ThemedBackground), findsNothing);
        expect(on(Panel), findsNothing);
        final texts = tester
            .widgetList<RichText>(on(RichText))
            .map((t) => t.text.style!)
            .where((style) => style.fontFamily != 'MaterialIcons');
        // The title, the date and at least the first paragraph.
        expect(texts.length, greaterThan(2), reason: '$theme $size');
        for (final style in texts) {
          expect(style.fontFamily, isNot(anyOf('Nunito', 'Fredoka')));
          expect(style.color, const Color(0xFF222222));
          expect(style.fontSize, greaterThanOrEqualTo(14));
        }
        // The clock and the battery sign: dark on the white page, and as the
        // colours of the game need them again after it.
        Brightness? signs() {
          final style = SystemChrome.latestStyle;
          expect(style?.systemNavigationBarColor, isNull);
          return style?.statusBarIconBrightness;
        }

        expect(signs(), Brightness.dark);
        await tester.tap(on(IconButton));
        await settle(tester);
        expect(page, findsNothing);
        expect(signs(), app.theme.dark ? Brightness.light : Brightness.dark);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the licences of fonts and software can be read', (tester) async {
    setScreen(tester, const Size(390, 844));
    final (app, _) = services(stored: {'tutorialDone': true});
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    await tester.runAsync(() async {
      showTerms(tester.element(find.byType(HomeScreen)));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await settle(tester);
    final list = find.descendant(
      of: find.byType(ListView),
      matching: find.byType(Scrollable),
    );
    await tester.scrollUntilVisible(
      find.text('Licenses'),
      2000,
      scrollable: list,
    );
    await tester.tap(find.text('Licenses'));
    await settle(tester);
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    addFontLicences();
    final names = await tester.runAsync(
      () => LicenseRegistry.licenses
          .expand((l) => l.packages)
          .where((p) => p == 'Fredoka' || p == 'Nunito')
          .toSet(),
    );
    expect(names, {'Fredoka', 'Nunito'});
  });
}
