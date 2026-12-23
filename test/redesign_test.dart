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
import 'package:blox/ui/effects.dart';
import 'package:blox/ui/game_theme.dart';
import 'package:blox/ui/themes_screen.dart';
import 'package:flutter/services.dart';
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

    for (final wave in [false, true]) {
      test('a clear reuses the block images of the board (wave: $wave)', () {
        final theme = GameTheme.all.first;
        final board = Board();
        final clear = Clearing(
          {for (var c = 0; c < 8; c++) Cell(3, c): c % 7},
          from: const Rect.fromLTWH(3, 3, 1, 1),
          wave: wave,
          rows: const [3],
        );
        void frame(double t) => BoardPainter(
          board: board,
          theme: theme,
          dpr: 3,
          visualsOf: () => BoardVisuals(clears: [clear..progress = t]),
        ).paint(Canvas(ui.PictureRecorder()), const Size.square(360));
        frame(0);
        final before = BlockArt.cached;
        for (var i = 1; i <= 60; i++) {
          frame(i / 61);
        }
        // At most one free-standing block for each colour, not one per frame.
        expect(BlockArt.cached - before, lessThanOrEqualTo(7));
      });
    }

    test('a wave reaches every cell in time, the nearest ones first', () {
      // A 4 x 1 piece in the right-hand column clears four rows.
      final clear = Clearing(
        {
          for (var r = 2; r < 6; r++)
            for (var c = 0; c < 8; c++) Cell(r, c): 1,
        },
        from: const Rect.fromLTWH(7, 2, 1, 4),
        wave: true,
      );
      for (var r = 2; r < 6; r++) {
        for (var c = 0; c < 7; c++) {
          expect(
            clear.arrival(Cell(r, c)),
            greaterThan(clear.arrival(Cell(r, c + 1))),
          );
        }
      }
      final times = clear.cells.keys.map(clear.arrival);
      expect(times.reduce(min), lessThan(0.06), reason: 'nothing waits');
      expect(times.reduce(max) + Clearing.melt, lessThanOrEqualTo(1));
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

    List<Clearing> clears(WidgetTester tester) =>
        (tester
                    .widget<CustomPaint>(
                      find.byWidgetPredicate(
                        (w) => w is CustomPaint && w.painter is BoardPainter,
                      ),
                    )
                    .painter!
                as BoardPainter)
            .visualsOf()
            .clears
            .toList();

    List<String> words(WidgetTester tester) => tester
        .widget<EffectsLayer>(find.byType(EffectsLayer))
        .controller
        .words
        .toList();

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
      testWidgets('$lines lines go in one wave that starts at once', (
        tester,
      ) async {
        final felt = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              felt.add('${call.arguments}');
            }
            return null;
          },
        );
        final g = await start(tester, lines);
        final board = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is BoardPainter,
        );
        final place = tester.getRect(board);
        g.place(0, 8 - lines, 4);
        await tester.pump();
        final clear = clears(tester).single;
        expect(clear.wave, isTrue);
        expect(clear.cells, hasLength(lines * 8));
        expect(words(tester), [word], reason: 'the word comes along');

        // It moves on in every frame, and the board itself never does.
        const frame = Duration(milliseconds: 16);
        final time = SoundService.after(lines);
        var before = 0.0;
        for (var t = frame; t < time - frame; t += frame) {
          await tester.pump(frame);
          expect(clear.progress, greaterThan(before));
          expect(clear.progress - before, lessThan(0.03));
          before = clear.progress;
          expect(tester.getRect(board), place);
        }
        await wait(tester, frame * 3);
        expect(clears(tester), isEmpty, reason: 'all gone');
        expect(felt, ['HapticFeedbackType.heavyImpact'], reason: 'felt once');
        await wait(tester, const Duration(milliseconds: 700));
        expect(words(tester), isEmpty);
        await tester.pumpWidget(const SizedBox());
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });
    }

    testWidgets('a quick next move is never hidden by lines that still go', (
      tester,
    ) async {
      final g = await start(tester, 4);
      g.place(0, 4, 4);
      await tester.pump();
      await wait(tester, const Duration(milliseconds: 200));
      expect(clears(tester).single.cells, hasLength(32));
      g.place(1, 7, 0);
      await tester.pump(const Duration(milliseconds: 16));
      final cells = clears(tester).single.cells;
      expect(cells, hasLength(30));
      expect(cells.keys.every((c) => g.board.isEmpty(c.row, c.col)), isTrue);
      await wait(tester, const Duration(seconds: 1));
      expect(clears(tester), isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('a quick next clear does not cut the first one short', (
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
      final first = clears(tester).single;
      final so = first.progress;
      g.place(1, 0, 0);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      final [one, two] = clears(tester);
      expect(one, same(first));
      expect(one.progress, greaterThan(so), reason: 'it just goes on');
      expect((two.wave, two.cells.length), (false, 8));
      // The new words take the place of the old ones, softly.
      expect(words(tester), ['Amazing!', 'Combo ×2']);
      await wait(tester, const Duration(milliseconds: 200));
      expect(words(tester), ['Combo ×2']);
      await wait(tester, const Duration(seconds: 1));
      expect(clears(tester), isEmpty);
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
