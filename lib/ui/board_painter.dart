import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../game/board.dart';
import '../game/piece.dart';
import 'art.dart';
import 'block_painter.dart';
import 'game_theme.dart';

/// Everything the board needs to draw one frame.
class BoardVisuals {
  const BoardVisuals({
    this.ghost = const {},
    this.ghostColor,
    this.previewClear = const {},
    this.clearing = const {},
    this.clearOrigin,
    this.clearProgress = 1,
    this.big,
    this.landing = const {},
    this.landingFrom = Offset.zero,
    this.landProgress = 1,
    this.gems = const {},
    this.sweepRows = const [],
    this.sweepCols = const [],
    this.lossProgress = 0,
  });

  /// Cells the dragged piece would occupy.
  final Set<Cell> ghost;
  final int? ghostColor;

  /// Cells in lines the dragged piece would complete (shown in its colour).
  final Set<Cell> previewClear;

  /// Cells being cleared right now -> their colour.
  final Map<Cell, int> clearing;
  final Cell? clearOrigin;

  /// 0..1 progress of the clear animation.
  final double clearProgress;

  /// Three or more lines at once don't go straight away: they fill with light
  /// ([charge] 0..1) and burst on the second hit of the sound ([burst] 0..1).
  final ({double charge, double burst})? big;

  /// The piece that was just placed glides from where the finger let go
  /// ([landingFrom], relative to its place) into its place. Then light runs
  /// along every edge where it touches something.
  final Set<Cell> landing;
  final Offset landingFrom;
  final double landProgress;

  /// Blocks holding a gem (Journey gem levels).
  final Set<Cell> gems;

  /// Full rows / columns being cleared: a band of light sweeps along them.
  final List<int> sweepRows;
  final List<int> sweepCols;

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
    _paintClearing(canvas, v, landing, glide, cell, cellRect);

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

    _paintSweep(canvas, v, size, cell, pad);
    _paintRipple(canvas, v, size, cellRect);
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

  /// A soft band of light travels along each cleared row (left to right) and
  /// column (top to bottom) at the start of the clear.
  void _paintSweep(
    Canvas canvas,
    BoardVisuals visuals,
    Size size,
    double cell,
    double pad,
  ) {
    final t = visuals.clearProgress;
    if (t >= 0.6 || (visuals.sweepRows.isEmpty && visuals.sweepCols.isEmpty)) {
      return;
    }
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
    for (final row in visuals.sweepRows) {
      final r = Rect.fromLTWH(
        pad + pos - band / 2,
        pad + row * cell,
        band,
        cell,
      );
      canvas.drawRect(r, bandPaint(r, true));
    }
    for (final col in visuals.sweepCols) {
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

  /// Cleared blocks light up, swell a little and vanish, in a wave spreading
  /// out from where the piece landed.
  void _paintClearing(
    Canvas canvas,
    BoardVisuals visuals,
    Set<Cell> landing,
    Offset glide,
    double cell,
    Rect Function(int, int) cellRect,
  ) {
    final big = visuals.big;
    final t = visuals.clearProgress;
    if (visuals.clearing.isEmpty || (big?.burst ?? t) >= 1) return;
    final origin = visuals.clearOrigin ?? const Cell(0, 0);
    for (final MapEntry(key: pos, value: color) in visuals.clearing.entries) {
      final dist = (pos.row - origin.row).abs() + (pos.col - origin.col).abs();
      final double local, glow;
      if (big != null) {
        // Light fills the lines from the piece outwards and gathers until
        // they burst.
        local = ((big.burst - min(dist * 0.035, 0.3)) / 0.7).clamp(0.0, 1.0);
        final lit = ((big.charge * 1.45 - dist * 0.06) / 0.7).clamp(0.0, 1.0);
        // On a dark board the same light would dazzle.
        final (gather, flash) = theme.dark ? (0.42, 0.58) : (0.62, 0.85);
        glow = big.burst > 0 ? flash : gather * Curves.easeOut.transform(lit);
      } else {
        // The piece is home before its lines go.
        final delay = 0.09 + min(dist * 0.04, 0.38);
        local = ((t - delay) / 0.5).clamp(0.0, 1.0);
        glow = local < 0.3 ? 0.25 + 0.55 * local / 0.3 : 0.8;
      }
      if (local >= 1) continue;
      final (swell, until, shrink) = big == null
          ? (0.08, 0.3, Curves.easeInCubic)
          : (0.14, 0.16, Curves.easeInQuad);
      final scale = local < until
          ? 1 + swell * sin(pi / 2 * local / until)
          : (1 + swell) * (1 - shrink.transform((local - until) / (1 - until)));
      var rect = cellRect(pos.row, pos.col);
      if (landing.contains(pos)) rect = rect.shift(glide);
      rect = Rect.fromCenter(
        center: rect.center,
        width: rect.width * scale,
        height: rect.height * scale,
      );
      if (rect.width <= 0.5) continue;
      // At rest the line is still one closed band.
      final joins = local > 0
          ? Joins.none
          : Joins.at(
              pos.row,
              pos.col,
              (r, c) => visuals.clearing.containsKey(Cell(r, c)),
            );
      BlockArt.draw(
        canvas,
        rect,
        theme.blocks[color],
        dpr,
        size: cell,
        opacity: 1 - local * 0.4,
        joins: joins,
      );
      canvas.drawRRect(
        BlockArt.outline(rect, joins),
        Paint()..color = Colors.white.withValues(alpha: glow * (1 - local)),
      );
    }
  }

  /// Three or more lines at once send a ring of light over the whole board.
  void _paintRipple(
    Canvas canvas,
    BoardVisuals visuals,
    Size size,
    Rect Function(int, int) cellRect,
  ) {
    final t = visuals.clearProgress;
    if (t >= 1 || visuals.sweepRows.length + visuals.sweepCols.length < 3) {
      return;
    }
    final origin = visuals.clearOrigin ?? const Cell(0, 0);
    final center = cellRect(origin.row, origin.col).center;
    final radius = size.width * 1.35 * Curves.easeOutCubic.transform(t) + 1;
    final light = Colors.white.withValues(alpha: 0.75 * (1 - t));
    final none = Colors.white.withValues(alpha: 0);
    final board = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(cornerRadius(size.width, this.board.size)),
    );
    canvas.drawRRect(
      board,
      Paint()
        ..shader = RadialGradient(
          colors: [none, none, light, none],
          stops: const [0, 0.68, 0.88, 1],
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
