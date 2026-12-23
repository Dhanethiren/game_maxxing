import 'dart:convert';
import 'dart:math';

import 'package:block_cubs/game/game_state.dart';
import 'package:block_cubs/game/level.dart';
import 'package:block_cubs/game/piece.dart';
import 'package:block_cubs/main.dart';
import 'package:block_cubs/ui/game_theme.dart';
import 'package:block_cubs/ui/themes_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lifecycle_test.dart' show playMove, settle;
import 'widget_test.dart' show makeServices, setScreen;

void main() {
  test('three themes are free, and exactly those are owned from the start', () {
    final free = {
      for (final t in GameTheme.all)
        if (t.price == 0) t.id,
    };
    expect(free, {'dawn', 'ocean', 'night'});
    expect(makeServices().profile.ownedThemes, free);
  });

  group('Sleeping cubs', () {
    test('each has a block under it, and never sits on a gem', () {
      for (var seed = 0; seed < 30; seed++) {
        final g = GameState(
          level: seed.isEven ? LevelSpec.generate(seed + 1) : null,
          random: Random(seed),
        );
        for (var i = 0; i < 40 && !g.isGameOver; i++) {
          playMove(g);
          for (final c in g.cubs) {
            expect(g.board.at(c.row, c.col), isNotNull, reason: '$seed/$i');
            expect(g.gems, isNot(contains(c)));
          }
        }
      }
    });

    test('are saved with the game, and old saves still load', () {
      final g = GameState(random: Random(5));
      for (var i = 0; i < 6; i++) {
        playMove(g);
      }
      expect(g.cubs, isNotEmpty);
      final json = jsonEncode(g.toJson());
      expect(
        GameState.fromJson(jsonDecode(json) as Map<String, dynamic>)!.cubs,
        g.cubs,
      );
      final old = (jsonDecode(json) as Map<String, dynamic>)..remove('cubs');
      expect(GameState.fromJson(old)!.cubs, isEmpty);
    });

    test('every piece has its face on one of its own cells', () {
      final random = Random(1);
      for (var i = 0; i < 40; i++) {
        final g = GameState(random: random);
        for (final Piece? p in g.tray) {
          expect(p!.cells, contains(p.faceCell));
        }
      }
    });
  });

  testWidgets('the Journey starts at the bottom and climbs up', (tester) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(
      stored: {
        'journeyLevel': 3,
        'journeyStars': '{"1":3,"2":2}',
        'tutorialDone': true,
      },
    );
    await tester.pumpWidget(BlockCubsApp(services: services));
    await settle(tester);
    await tester.tap(find.byIcon(Icons.map_rounded));
    await settle(tester);
    double y(int level) => tester.getCenter(find.text('$level')).dy;
    expect(y(1), greaterThan(y(2)));
    expect(y(2), greaterThan(y(3)));
    expect(y(3), greaterThan(y(4)));

    // A locked level does nothing; an open one shows its goal first.
    await tester.tap(find.text('4'));
    await settle(tester);
    expect(find.text('Level 4'), findsNothing);
    await tester.tap(find.text('2'));
    await settle(tester);
    expect(find.text('Level 2'), findsOneWidget);
    expect(find.text(LevelSpec.generate(2).goalText), findsOneWidget);
    await tester.tap(find.text('Play level 2'));
    await settle(tester);
    expect(find.textContaining('Level 2'), findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a new player can switch to a free theme without coins', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final services = makeServices(stored: {'tutorialDone': true});
    await tester.pumpWidget(BlockCubsApp(services: services));
    await settle(tester);
    await tester.tap(find.text('Themes'));
    await settle(tester);
    expect(find.byType(ThemesScreen), findsOneWidget);
    expect(find.text('Free'), findsAtLeastNWidgets(2));
    await tester.tap(find.text('Use').first);
    await settle(tester);
    expect(services.profile.selectedTheme, 'ocean');
    expect(services.profile.coins, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
