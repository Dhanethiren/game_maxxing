import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../game/board.dart';
import '../game/piece.dart';
import 'art.dart';
import 'block_painter.dart';
import 'game_theme.dart';

/// Lines on their way out.
class Clearing {
  Clearing(
    this.cells, {
    required this.from,
    this.wave = false,
    this.rows = const [],
    this.cols = const [],
  });

  /// The blocks that go -> their colour.
  final Map<Cell, int> cells;

  /// Where it starts, in cells: the place of the piece that did it.
  final Rect from;

  /// Three or more lines at once go in one long wave: light runs from the
  /// piece over the board, and the blocks melt away behind it.
  final bool wave;

  /// Full rows and columns; a band of light sweeps along them.
  final List<int> rows, cols;

  /// 0..1
  double progress = 0;

  /// The wave in parts of its whole time: when it sets off, how long it takes
  /// from one block to the next, and how long a block takes to melt.
  static const _start = 0.05, _pace = 0.054, melt = 0.5;

  /// How far the light has come, in blocks from the piece.
  double get reach => max(0, progress - _start) / _pace;

  /// When the light gets to [cell].
  double arrival(Cell cell) {
    double beyond(double at, double low, double high) =>
        max(0, max(low - at, at + 1 - high));
    return _start +
        _pace *
            Offset(
              beyond(cell.col.toDouble(), from.left, from.right),
              beyond(cell.row.toDouble(), from.top, from.bottom),
            ).distance;
  }
}

/// Everything the board needs to draw one frame.
class BoardVisuals {
  const BoardVisuals({
    this.ghost = const {},
    this.ghostColor,
    this.previewClear = const {},
    this.clears = const [],
    this.landing = const {},
    this.landingFrom = Offset.zero,
    this.landProgress = 1,
    this.gems = const {},
    this.lossProgress = 0,
  });

  /// Cells the dragged piece would occupy.
  final Set<Cell> ghost;
  final int? ghostColor;

  /// Cells in lines the dragged piece would complete (shown in its colour).
  final Set<Cell> previewClear;

  /// Usually one at most; after a quick next clear two run side by side.
  final Iterable<Clearing> clears;

  /// The piece that was just placed glides from where the finger let go
  /// ([landingFrom], relative to its place) into its place. Then light runs
  /// along every edge where it touches something.
  final Set<Cell> landing;
  final Offset landingFrom;
  final double landProgress;

  /// Blocks holding a gem (Journey gem levels).
  final Set<Cell> gems;

  /// 0..1 "no more moves" wave that fades the blocks to grey.
  final double lossProgress;
}

class BoardPainter extends CustomPainter {
  /// [visualsOf] is read at paint time and [repaint] (animations, drag
  /// moves) triggers repaints directly, so the board animates without
  /// rebuilding the rest of the screen.
  BoardPainter({
    required this.board,
    required this.theme,
    required this.visualsOf,
    required this.dpr,
    super.repaint,
  });

  final Board board;
  final GameTheme theme;
  final BoardVisuals Function() visualsOf;
  final double dpr;

  /// Padding inside the board frame, as a fraction of a cell.
  static const double framePadding = 0.18;

  /// Size of one cell for a board drawn at [side] x [side].
  static double cellSize(double side, int n) => side / (n + framePadding * 2);

  /// Radius of the board's corners: they follow the corners of the blocks.
  static double cornerRadius(double side, int n) =>
      cellSize(side, n) * (framePadding + BlockArt.corner);

  /// Part of the landing that is the glide; the rest is the light.
  static const _glide = 0.24;

  @override
  void paint(Canvas canvas, Size size) {
    final v = visualsOf();
    final n = board.size;
    final cell = cellSize(size.width, n);
    final pad = cell * framePadding;

    for (final clear in v.clears) {
      if (clear.wave) _paintAura(canvas, clear, size, cell);
    }

    // The empty board is drawn once per theme and size, then reused.
    final bg = _background(size, n, cell, pad);
    canvas.drawImageRect(
      bg,
      Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );

    Rect cellRect(int r, int c) =>
        Rect.fromLTWH(pad + c * cell, pad + r * cell, cell, cell);
    bool filled(int r, int c) =>
        r >= 0 && c >= 0 && r < n && c < n && !board.isEmpty(r, c);

    final ghostColor = v.ghostColor == null
        ? null
        : theme.blocks[v.ghostColor!];
    final landing = v.landProgress < 1 ? v.landing : const <Cell>{};
    final arrive = Curves.easeOutCubic.transform(
      (v.landProgress / _glide).clamp(0.0, 1.0),
    );
    final glide = v.landingFrom * (1 - arrive);

    // Seams first, then the blocks on top of them.
    final blocks = <(Cell, Rect, Color, int)>[];
    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final value = board.at(r, c), pos = Cell(r, c);
        if (value == null || landing.contains(pos)) continue;
        final color = ghostColor != null && v.previewClear.contains(pos)
            ? ghostColor
            : theme.blocks[value];
        final joins = Joins.at(r, c, filled);
        blocks.add((pos, cellRect(r, c), color, joins));
        BlockArt.bridge(canvas, blocks.last.$2, color, dpr, joins);
      }
    }
    for (final (pos, rect, color, joins) in blocks) {
      BlockArt.draw(canvas, rect, color, dpr, joins: joins);
      if (v.lossProgress > 0) {
        // Grey-out wave from the top-left corner: cross-fade to a muted
        // block (two cached images per colour, nothing new per frame).
        final local =
            ((v.lossProgress - (pos.row + pos.col) / (2 * n) * 0.6) / 0.4)
                .clamp(0.0, 1.0);
        if (local > 0) {
          BlockArt.draw(
            canvas,
            rect,
            tone(color, 0.01, 0.16),
            dpr,
            opacity: local,
            joins: joins,
          );
        }
      }
      if (v.gems.contains(pos)) paintGem(canvas, rect);
    }

    if (landing.isNotEmpty) {
      _paintLanding(canvas, v, landing, glide, arrive, cell, cellRect, filled);
    }
    Rect place(Cell pos) {
      final rect = cellRect(pos.row, pos.col);
      return landing.contains(pos) ? rect.shift(glide) : rect;
    }

    for (final clear in v.clears) {
      clear.wave
          ? _paintWave(canvas, clear, cell, place)
          : _paintLines(canvas, clear, cell, place);
    }

    // The next piece stays visible above lines that are still going.
    if (ghostColor != null && v.previewClear.isNotEmpty) {
      // The line is about to go: it lights up.
      final glow = Paint()..color = Colors.white.withValues(alpha: 0.26);
      for (final pos in v.previewClear) {
        canvas.drawRect(cellRect(pos.row, pos.col), glow);
      }
    }
    if (ghostColor != null) {
      for (final pos in v.ghost) {
        BlockArt.draw(
          canvas,
          cellRect(pos.row, pos.col),
          ghostColor,
          dpr,
          opacity: v.previewClear.contains(pos) ? 0.8 : 0.42,
          joins: Joins.at(
            pos.row,
            pos.col,
            (r, c) => v.ghost.contains(Cell(r, c)),
          ),
        );
      }
    }

    for (final clear in v.clears) {
      clear.wave
          ? _paintFront(canvas, clear, size, cell, pad)
          : _paintSweep(canvas, clear, cell, pad);
    }
  }

  /// The placed piece slides home as one body, then the seams where it
  /// touches a neighbour or the wall light up for a moment.
  void _paintLanding(
    Canvas canvas,
    BoardVisuals v,
    Set<Cell> landing,
    Offset glide,
    double arrive,
    double cell,
    Rect Function(int, int) cellRect,
    bool Function(int, int) filled,
  ) {
    final here = landing.where((p) => !board.isEmpty(p.row, p.col)).toList();
    if (here.isEmpty) return;
    final color = theme.blocks[board.at(here.first.row, here.first.col)!];
    final gliding = arrive < 1;
    if (gliding) {
      var bounds = cellRect(here.first.row, here.first.col);
      for (final p in here) {
        bounds = bounds.expandToInclude(cellRect(p.row, p.col));
      }
      final scale = 1 + 0.05 * (1 - arrive);
      canvas
        ..save()
        ..translate(bounds.center.dx + glide.dx, bounds.center.dy + glide.dy)
        ..scale(scale)
        ..translate(-bounds.center.dx, -bounds.center.dy);
    }
    for (final p in here) {
      final joins = gliding
          ? Joins.at(p.row, p.col, (r, c) => landing.contains(Cell(r, c)))
          : Joins.at(p.row, p.col, filled);
      final rect = cellRect(p.row, p.col);
      BlockArt.draw(canvas, rect, color, dpr, joins: joins);
      if (v.gems.contains(p)) paintGem(canvas, rect);
    }
    if (gliding) {
      canvas.restore();
      return;
    }

    final t = (v.landProgress - _glide) / (1 - _glide);
    final alpha = Curves.easeOut.transform(1 - t);
    // The piece itself brightens a touch, as if it had clicked in.
    final flash = Paint()
      ..color = Colors.white.withValues(alpha: 0.24 * alpha * alpha);
    final seams = Path();
    final n = board.size;
    for (final p in here) {
      final rect = cellRect(p.row, p.col);
      final joins = Joins.at(p.row, p.col, filled);
      canvas.drawRRect(BlockArt.outline(rect, joins), flash);
      for (final (dr, dc, a, b) in [
        (-1, 0, rect.topLeft, rect.topRight),
        (1, 0, rect.bottomLeft, rect.bottomRight),
        (0, -1, rect.topLeft, rect.bottomLeft),
        (0, 1, rect.topRight, rect.bottomRight),
      ]) {
        final r = p.row + dr, c = p.col + dc;
        if (landing.contains(Cell(r, c))) continue;
        final wall = r < 0 || c < 0 || r >= n || c >= n;
        if (!wall && !filled(r, c)) continue;
        seams
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
    }
    Paint line(double width, double opacity) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = cell * width
      ..color = Colors.white.withValues(alpha: opacity * alpha);
    canvas
      ..drawPath(
        seams,
        line(0.16, 0.5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.07),
      )
      ..drawPath(seams, line(0.05, 0.95));
  }

  /// One or two lines: a soft band of light travels along each row (left to
  /// right) and column (top to bottom) at the start.
  void _paintSweep(Canvas canvas, Clearing clear, double cell, double pad) {
    final t = clear.progress;
    if (t >= 0.6) return;
    final k = Curves.easeOut.transform(t / 0.6);
    final length = cell * 8;
    final band = cell * 2.2;
    final pos = -band + (length + band * 2) * k;
    final alpha = (1 - k) * 0.8;
    Paint bandPaint(Rect r, bool horizontal) =>
        Paint()
          ..shader = LinearGradient(
            begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
            end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
            colors: [
              Colors.white.withValues(alpha: 0),
              Colors.white.withValues(alpha: alpha),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(r);
    canvas
      ..save()
      ..clipRect(Rect.fromLTWH(pad, pad, length, length));
    for (final row in clear.rows) {
      final r = Rect.fromLTWH(
        pad + pos - band / 2,
        pad + row * cell,
        band,
        cell,
      );
      canvas.drawRect(r, bandPaint(r, true));
    }
    for (final col in clear.cols) {
      final r = Rect.fromLTWH(
        pad + col * cell,
        pad + pos - band / 2,
        cell,
        band,
      );
      canvas.drawRect(r, bandPaint(r, false));
    }
    canvas.restore();
  }

  /// One or two lines: the blocks light up, swell a little and vanish, one
  /// after the other from where the piece landed.
  void _paintLines(
    Canvas canvas,
    Clearing clear,
    double cell,
    Rect Function(Cell) place,
  ) {
    for (final MapEntry(key: pos, value: color) in clear.cells.entries) {
      final dist =
          (pos.row - clear.from.top).abs() + (pos.col - clear.from.left).abs();
      // The piece is home before its lines go.
      final delay = 0.09 + min(dist * 0.04, 0.38);
      final local = ((clear.progress - delay) / 0.5).clamp(0.0, 1.0);
      if (local >= 1) continue;
      final scale = local < 0.3
          ? 1 + 0.08 * sin(pi / 2 * local / 0.3)
          : 1.08 * (1 - Curves.easeInCubic.transform((local - 0.3) / 0.7));
      final glow = local < 0.3 ? 0.25 + 0.55 * local / 0.3 : 0.8;
      _paintLeaving(
        canvas,
        clear,
        pos,
        color,
        place(pos),
        cell,
        closed: local == 0,
        scale: scale,
        opacity: 1 - local * 0.4,
        light: glow * (1 - local) / (1 - local * 0.4),
      );
    }
  }

  /// Three or more lines: the light of the wave fills each block as it passes,
  /// and the block melts away and upwards behind it. Every curve starts and
  /// ends softly: nothing waits, swells or bursts.
  void _paintWave(
    Canvas canvas,
    Clearing clear,
    double cell,
    Rect Function(Cell) place,
  ) {
    // On a dark board the same light would dazzle.
    final glow = theme.dark ? 0.22 : 0.3;
    for (final MapEntry(key: pos, value: color) in clear.cells.entries) {
      final t = (clear.progress - clear.arrival(pos)) / Clearing.melt;
      if (t >= 1) continue;
      final gone = _ease((t - 0.15) / 0.85);
      _paintLeaving(
        canvas,
        clear,
        pos,
        color,
        place(pos).translate(0, -0.4 * cell * gone),
        cell,
        closed: gone == 0,
        scale: 1 - 0.8 * gone,
        opacity: 1 - _ease((t - 0.55) / 0.45),
        light: glow * _ease(t / 0.35) * (1 - 0.6 * gone),
      );
    }
  }

  static double _ease(double t) =>
      Curves.easeInOutSine.transform(t.clamp(0.0, 1.0));

  /// One block on its way out, with [light] on top.
  void _paintLeaving(
    Canvas canvas,
    Clearing clear,
    Cell pos,
    int color,
    Rect rect,
    double cell, {
    required bool closed,
    required double scale,
    required double opacity,
    required double light,
  }) {
    final box = Rect.fromCenter(
      center: rect.center,
      width: rect.width * scale,
      height: rect.height * scale,
    );
    if (box.width <= 0.5) return;
    // At rest the line is still one closed band.
    final joins = closed
        ? Joins.at(
            pos.row,
            pos.col,
            (r, c) => clear.cells.containsKey(Cell(r, c)),
          )
        : Joins.none;
    BlockArt.draw(
      canvas,
      box,
      theme.blocks[color],
      dpr,
      size: cell,
      opacity: opacity,
      joins: joins,
    );
    if (light <= 0) return;
    canvas.drawRRect(
      BlockArt.outline(box, joins),
      Paint()..color = Colors.white.withValues(alpha: light * opacity),
    );
  }

  /// Light behind the board that swells with the wave and fades with it.
  void _paintAura(Canvas canvas, Clearing clear, Size size, double cell) {
    final strength = sin(pi * Curves.easeOutSine.transform(clear.progress));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        (Offset.zero & size).inflate(cell * 0.1),
        Radius.circular(cornerRadius(size.width, board.size)),
      ),
      Paint()
        ..color = (theme.dark ? theme.action : theme.accent).withValues(
          alpha: 0.5 * strength,
        )
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.35),
    );
  }

  /// The wave itself: a soft ring of light that runs over the whole board.
  void _paintFront(
    Canvas canvas,
    Clearing clear,
    Size size,
    double cell,
    double pad,
  ) {
    final fade = 1 - clear.reach / 10;
    if (clear.reach <= 0 || fade <= 0) return;
    final center = Offset(pad, pad) + clear.from.center * cell;
    // The ring is 3 blocks wide, brightest where the blocks light up.
    final radius =
        cell * (clear.reach + clear.from.size.shortestSide / 2 + 1.2);
    double stop(double blocks) => (1 - blocks * cell / radius).clamp(0.0, 1.0);
    final light = Colors.white.withValues(
      alpha: (theme.dark ? 0.32 : 0.6) * min(1, clear.reach) * fade,
    );
    final none = Colors.white.withValues(alpha: 0);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(cornerRadius(size.width, board.size)),
      ),
      Paint()
        ..shader = RadialGradient(
          colors: [none, light, none],
          stops: [stop(3), stop(1.2), 1],
        ).createShader(Rect.fromCircle(center: center, radius: radius)),
    );
  }

  static final _bgCache = <(String, int, int), ui.Image>{};

  ui.Image _background(Size size, int n, double cell, double pad) {
    final px = (size.width * dpr).round().clamp(16, 4096);
    return _bgCache.putIfAbsent((theme.id, px, n), () {
      if (_bgCache.length > 12) _bgCache.clear();
      final recorder = ui.PictureRecorder();
      paintEmptyBoard(Canvas(recorder)..scale(px / size.width), size, theme, n);
      return recorder.endRecording().toImageSync(px, px);
    });
  }

  @override
  bool shouldRepaint(BoardPainter old) => true;
}

/// The board without blocks: a smooth tray with [n] x [n] shallow wells.
void paintEmptyBoard(Canvas canvas, Size size, GameTheme theme, int n) {
  final cell = BoardPainter.cellSize(size.width, n);
  final pad = cell * BoardPainter.framePadding;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(BoardPainter.cornerRadius(size.width, n)),
    ),
    Paint()..color = theme.board,
  );
  final radius = Radius.circular(cell * BlockArt.corner * 0.9);
  final shade = Paint()
    ..color = tone(theme.emptyCell, theme.dark ? -0.05 : -0.035);
  final floor = Paint()..color = theme.emptyCell;
  for (var r = 0; r < n; r++) {
    for (var c = 0; c < n; c++) {
      final well = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          pad + c * cell,
          pad + r * cell,
          cell,
          cell,
        ).deflate(cell * 0.026),
        radius,
      );
      canvas
        ..drawRRect(well, shade)
        ..save()
        ..clipRRect(well)
        ..drawRRect(well.shift(Offset(0, cell * 0.028)), floor)
        ..restore();
    }
  }
}

/// The gem set into a block.
void paintGem(Canvas canvas, Rect cell) => Art.paint(
  canvas,
  Rect.fromCenter(
    center: cell.center.translate(0, -cell.height * 0.02),
    width: cell.width * 0.66,
    height: cell.height * 0.66,
  ),
  GameIcon.gem,
);
