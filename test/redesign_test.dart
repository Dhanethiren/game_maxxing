import 'dart:convert';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:blox/audio/sound_service.dart';
import 'package:blox/game/board.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/game/level.dart';
import 'package:blox/game/piece.dart';
import 'package:blox/main.dart';
import 'package:blox/ui/block_painter.dart';
import 'package:blox/ui/board_painter.dart';
import 'package:blox/ui/game_theme.dart';
import 'package:blox/ui/themes_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'lifecycle_test.dart' show playMove, settle;
import 'widget_test.dart' show gameApp, makeServices, setScreen;

/// What [paint] draws on white, as a function from a pixel to its colour.
Future<Color Function(int x, int y)> pixels(
  int width,
  int height,
  void Function(Canvas) paint,
) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
  paint(canvas);
  final image = await recorder.endRecording().toImage(width, height);
  final data = (await image.toByteData())!;
  return (x, y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(
      255,
      data.getUint8(i),
      data.getUint8(i + 1),
      data.getUint8(i + 2),
    );
  };
}

void main() {
  test('three themes are free, and exactly those are owned from the start', () {
    final free = {
      for (final t in GameTheme.all)
        if (t.price == 0) t.id,
    };
    expect(free, {'dawn', 'ocean', 'night'});
    expect(makeServices().profile.ownedThemes, free);
  });

  group('Blocks fit together', () {
    test('a block knows which of its sides touch another one', () {
      // An L: (0,0), (1,0), (1,1).
      bool filled(int r, int c) =>
          const {(0, 0), (1, 0), (1, 1)}.contains((r, c));
      expect(Joins.at(0, 0, filled), Joins.bottom);
      expect(Joins.at(1, 0, filled), Joins.top | Joins.right);
      expect(Joins.at(1, 1, filled), Joins.left);
    });

    testWidgets('without a gap, and still with a clear edge between them', (
      tester,
    ) async {
      // Cell sizes that end between two pixels are the hard ones.
      for (final (cell, dpr) in [
        (43.78, 2.625),
        (38.1, 3.0),
        (31.33, 1.5),
        (44.0, 2.0),
      ]) {
        for (final color in GameTheme.all.first.blocks) {
          await tester.runAsync(() async {
            final w = (cell * 2 * dpr).floor(), h = (cell * dpr).floor();
            final at = await pixels(w, h, (canvas) {
              canvas.scale(dpr);
              paintPiece(
                canvas,
                Offset.zero,
                const [(0, 0), (0, 1)],
                color,
                cell,
                dpr,
              );
            });
            final face = at(w ~/ 4, h ~/ 2).computeLuminance();
            final seam = (cell * dpr).round();
            var darkest = 1.0;
            for (var x = seam - 4; x <= seam + 4; x++) {
              final light = at(x, h ~/ 2).computeLuminance();
              expect(light, lessThan(face * 1.12), reason: '$cell: a gap');
              darkest = min(darkest, light);
            }
            expect(darkest, lessThan(face * 0.85), reason: '$cell: no edge');
          });
        }
      }
    });

    test('the clear animation reuses the block images of the board', () {
      final theme = GameTheme.all.first;
      final board = Board();
      void frame(double t) => BoardPainter(
        board: board,
        theme: theme,
        dpr: 3,
        visualsOf: () => BoardVisuals(
          clearing: {for (var c = 0; c < 8; c++) Cell(3, c): c % 7},
          clearOrigin: const Cell(3, 3),
          clearProgress: t,
          sweepRows: const [3],
        ),
      ).paint(Canvas(ui.PictureRecorder()), const Size.square(360));
      frame(0);
      final before = BlockArt.cached;
      for (var i = 1; i <= 60; i++) {
        frame(i / 61);
      }
      // At most one free-standing block for each colour, not one per frame.
      expect(BlockArt.cached - before, lessThanOrEqualTo(7));
    });
  });

  group('three or more lines at once', () {
    /// A game whose first piece completes [lines] rows at the bottom.
    GameState ready(int lines) {
      final g = GameState(random: Random(4));
      for (var c = 0; c < 8; c++) {
        g.board.setCell(0, c, c < 3 ? 2 : null);
        for (var r = 8 - lines; r < 8; r++) {
          g.board.setCell(r, c, c == 4 ? null : c % 7);
        }
      }
      g.tray[0] = Piece([for (var k = 0; k < lines; k++) Cell(k, 0)], 4);
      g.tray[1] = const Piece([Cell(0, 0), Cell(0, 1)], 1);
      return g;
    }

    BoardVisuals visuals(WidgetTester tester) =>
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (w) => w is CustomPaint && w.painter is BoardPainter,
                      ),
                    )
                    .painter!
                as BoardPainter)
            .visualsOf();

    Future<void> wait(WidgetTester tester, Duration time) async {
      const frame = Duration(milliseconds: 10);
      for (var t = Duration.zero; t < time; t += frame) {
        await tester.pump(frame);
      }
    }

    Future<GameState> start(WidgetTester tester, int lines) async {
      setScreen(tester, const Size(390, 844));
      final g = ready(lines);
      await tester.pumpWidget(
        gameApp(makeServices(stored: {'tutorialDone': true}), g),
      );
      await tester.pump(const Duration(milliseconds: 400));
      return g;
    }

    for (final (lines, word) in [(3, 'Excellent!'), (4, 'Amazing!')]) {
      testWidgets('$lines lines glow, then go on the second hit', (
        tester,
      ) async {
        final g = await start(tester, lines);
        g.place(0, 8 - lines, 4);
        await tester.pump();
        const near = Duration(milliseconds: 40);
        final landing = SoundService.landing(lines);
        await wait(tester, landing - near);
        expect(visuals(tester).big!.burst, 0, reason: 'still closed');
        expect(visuals(tester).big!.charge, greaterThan(0.8));
        expect(find.text(word), findsNothing);

        await wait(tester, near * 2);
        expect(visuals(tester).big!.burst, inExclusiveRange(0, 0.3));
        expect(find.text(word), findsWidgets);
        await wait(tester, const Duration(milliseconds: 420));
        expect(visuals(tester).big!.burst, 1, reason: 'all gone');
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('a quick next move is never hidden by glowing lines', (
      tester,
    ) async {
      final g = await start(tester, 4);
      g.place(0, 4, 4);
      await tester.pump();
      await wait(tester, const Duration(milliseconds: 200));
      expect(visuals(tester).clearing, hasLength(32));
      g.place(1, 7, 0);
      await tester.pump(const Duration(milliseconds: 16));
      expect(visuals(tester).clearing, hasLength(30));
      expect(
        visuals(tester).clearing.keys
            .every((c) => g.board.isEmpty(c.row, c.col)),
        isTrue,
      );
      expect(visuals(tester).big!.burst, 0, reason: 'the rest still glows');
      await wait(tester, const Duration(seconds: 1));
      expect(find.text('Amazing!'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a quick next clear takes the glowing lines with it', (
      tester,
    ) async {
      final g = await start(tester, 4);
      for (var c = 0; c < 8; c++) {
        g.board.setCell(0, c, c > 1 ? 2 : null);
      }
      g.board.setCell(2, 0, 3);
      g.place(0, 4, 4);
      await tester.pump();
      await wait(tester, const Duration(milliseconds: 200));
      g.place(1, 0, 0);
      await tester.pump(const Duration(milliseconds: 16));
      expect(visuals(tester).clearing, hasLength(32 + 8));
      expect(visuals(tester).big, isNull, reason: 'one line goes at once');
      expect(find.text('Combo ×2'), findsWidgets);
      // The older word comes too late and stays away.
      await wait(tester, const Duration(milliseconds: 500));
      expect(find.text('Amazing!'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  });

  test('games saved by older versions still load', () {
    final g = GameState(random: Random(5));
    for (var i = 0; i < 6; i++) {
      playMove(g);
    }
    final json = jsonDecode(jsonEncode(g.toJson())) as Map<String, dynamic>;
    final old = GameState.fromJson({
      ...json,
      'faces': [3, 12],
      'elapsedMs': 81000,
    })!;
    expect(old.score, g.score);
    expect(old.board.cells, g.board.cells);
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
    await tester.pumpWidget(BloxApp(services: services));
    await settle(tester);
    await tester.tap(find.text('Journey · Level 3'));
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
    await tester.pumpWidget(BloxApp(services: services));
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
