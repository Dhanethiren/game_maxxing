import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../game/board.dart';
import '../game/piece.dart';
import 'block_painter.dart';
import 'block_face.dart';
import 'game_theme.dart';
import 'widgets.dart';

/// Everything the board needs to draw one frame.
class BoardVisuals {
  const BoardVisuals({
    this.ghost = const {},
    this.ghostColor,
    this.previewClear = const {},
    this.clearing = const {},
    this.clearOrigin,
    this.clearProgress = 1,
    this.settling = const {},
    this.settleProgress = 1,
    this.gems = const {},
    this.faces = const {},
    this.clearedFaces = const {},
    this.blinking = const {},
    this.glances = const {},
    this.watch,
    this.sweepRows = const [],
    this.sweepCols = const [],
    this.lossProgress = 0,
  });

  /// Cells the dragged piece would occupy.
  final Set<Cell> ghost;
  final int? ghostColor;

  /// Cells in lines the dragged piece would complete (highlighted in its colour).
  final Set<Cell> previewClear;

  /// Cells being cleared right now -> their colour.
  final Map<Cell, int> clearing;
  final Cell? clearOrigin;

  /// 0..1 progress of the clear animation.
  final double clearProgress;

  /// Cells that just landed, for a small "settle" bounce.
  final Set<Cell> settling;
  final double settleProgress;

  /// Blocks holding a gem (Journey gem levels).
  final Set<Cell> gems;

  /// Blocks with a face, and those whose line just cleared.
  final Set<Cell> faces;
  final Set<Cell> clearedFaces;

  /// Faces that blink right now, and those looking somewhere by themselves.
  final Set<Cell> blinking;
  final Map<Cell, Offset> glances;

  /// What all faces look at (the held piece), in the board's coordinates.
  final Offset? watch;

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

  /// Muted, slightly tinted grey used when the board is out of moves.
  static Color _muted(Color c) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withSaturation(hsl.saturation * 0.12)
        .withLightness((hsl.lightness * 0.92).clamp(0.0, 1.0))
        .toColor();
  }

  /// Padding inside the board frame, as a fraction of a cell.
  static const double framePadding = 0.18;

  /// Size of one cell for a board drawn at [side] x [side].
  static double cellSize(double side, int n) => side / (n + framePadding * 2);

  @override
  void paint(Canvas canvas, Size size) {
    final visuals = visualsOf();
    final n = board.size;
    final cell = cellSize(size.width, n);
    final pad = cell * framePadding;
    final gap = cell * 0.06;

    // Raised frame + recessed well + sunken empty cells, drawn once per
    // theme and size, then reused every frame.
    final bg = _background(size, n, cell, pad, gap);
    canvas.drawImageRect(
      bg,
      Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
      Offset.zero & size,
      Paint()..filterQuality = FilterQuality.medium,
    );

    Rect cellRect(int r, int c, [double scale = 1]) {
      final rect = Rect.fromLTWH(
        pad + c * cell + gap / 2,
        pad + r * cell + gap / 2,
        cell - gap,
        cell - gap,
      );
      if (scale == 1) return rect;
      return Rect.fromCenter(
        center: rect.center,
        width: rect.width * scale,
        height: rect.height * scale,
      );
    }

    final ghostColor = visuals.ghostColor == null
        ? null
        : theme.blocks[visuals.ghostColor!];

    for (var r = 0; r < n; r++) {
      for (var c = 0; c < n; c++) {
        final pos = Cell(r, c);
        final value = board.at(r, c);

        if (ghostColor != null && visuals.previewClear.contains(pos)) {
          // Line about to clear: show it glowing in the dragged piece's colour.
          BlockArt.draw(
            canvas,
            cellRect(r, c),
            ghostColor,
            dpr,
            variant: BlockArt.variantFor(r, c),
          );
          if (visuals.gems.contains(pos)) {
            paintGem(canvas, cellRect(r, c));
          } else if (visuals.faces.contains(pos)) {
            // Something good is about to happen.
            BlockFace.draw(
              canvas,
              cellRect(r, c),
              FaceMood.joy,
              dpr,
              look: value ?? 0,
            );
          }
          continue;
        }
        if (value != null) {
          final color = theme.blocks[value];
          var rect = cellRect(r, c);
          if (visuals.settling.contains(pos) && visuals.settleProgress < 1) {
            // Lands like jelly: wide and flat, then tall, then still.
            final t = visuals.settleProgress;
            final wobble = 0.13 * sin(2 * pi * t) * (1 - t);
            rect = Rect.fromLTRB(
              rect.left - rect.width * wobble / 2,
              rect.top + rect.height * wobble,
              rect.right + rect.width * wobble / 2,
              rect.bottom,
            );
          }
          final variant = BlockArt.variantFor(r, c);
          BlockArt.draw(canvas, rect, color, dpr, variant: variant);
          if (visuals.lossProgress > 0) {
            // Grey-out wave from the top-left corner: cross-fade to a muted
            // tile (two cached images per colour, no per-frame allocations).
            final local =
                ((visuals.lossProgress - (r + c) / (2 * n) * 0.6) / 0.4).clamp(
                  0.0,
                  1.0,
                );
            if (local > 0) {
              BlockArt.draw(
                canvas,
                rect,
                _muted(color),
                dpr,
                opacity: local,
                variant: variant,
              );
            }
          }
          if (visuals.gems.contains(pos)) {
            paintGem(canvas, rect);
          } else if (visuals.faces.contains(pos)) {
            final watch = visuals.watch;
            BlockFace.draw(
              canvas,
              rect,
              visuals.lossProgress > 0.5
                  ? FaceMood.asleep
                  : visuals.settling.contains(pos) && visuals.settleProgress < 1
                  ? FaceMood.joy
                  : visuals.blinking.contains(pos)
                  ? FaceMood.blink
                  : FaceMood.awake,
              dpr,
              look: value,
              gaze: watch != null
                  ? BlockFace.gazeTo(rect.center, watch, cell * 2)
                  : visuals.glances[pos] ?? Offset.zero,
              opacity: 1 - visuals.lossProgress * 0.25,
            );
          }
        } else if (ghostColor != null && visuals.ghost.contains(pos)) {
          BlockArt.draw(
            canvas,
            cellRect(r, c),
            ghostColor,
            dpr,
            opacity: 0.45,
            variant: BlockArt.variantFor(r, c),
          );
        }
      }
    }

    _paintClearing(canvas, visuals, cellRect, cell);
    _paintSweep(canvas, visuals, size, cell, pad);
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
    final alpha = (1 - k) * 0.85;
    Paint bandPaint(Rect r, bool horizontal) => Paint()
      ..blendMode = BlendMode.plus
      ..shader = LinearGradient(
        begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
        end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0),
          Colors.white.withValues(alpha: alpha),
          Colors.white.withValues(alpha: 0),
        ],
      ).createShader(r);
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
  }

  /// Cleared blocks flash bright, then shrink away in a wave spreading out
  /// from where the piece landed.
  void _paintClearing(
    Canvas canvas,
    BoardVisuals visuals,
    Rect Function(int, int, [double]) cellRect,
    double cell,
  ) {
    if (visuals.clearing.isEmpty || visuals.clearProgress >= 1) return;
    final origin = visuals.clearOrigin ?? const Cell(0, 0);
    final t = visuals.clearProgress;
    for (final MapEntry(key: pos, value: color) in visuals.clearing.entries) {
      final dist = (pos.row - origin.row).abs() + (pos.col - origin.col).abs();
      final delay = min(dist * 0.04, 0.4);
      final local = ((t - delay) / 0.55).clamp(0.0, 1.0);
      if (local >= 1) continue;
      final ease = Curves.easeInBack.transform(local).clamp(0.0, 1.0);
      final rect = cellRect(pos.row, pos.col, 1 - ease);
      if (rect.width <= 0.5) continue;
      BlockArt.draw(
        canvas,
        rect,
        theme.blocks[color],
        dpr,
        opacity: 1 - local * 0.5,
        variant: BlockArt.variantFor(pos.row, pos.col),
      );
      if (visuals.clearedFaces.contains(pos)) {
        BlockFace.draw(canvas, rect, FaceMood.joy, dpr, look: color);
      }
      final flash = (1 - local * 2.5).clamp(0.0, 1.0);
      if (flash > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, Radius.circular(rect.width * 0.25)),
          Paint()..color = Colors.white.withValues(alpha: 0.75 * flash),
        );
      }
    }
  }

  static final _bgCache = <(String, int, int), ui.Image>{};

  ui.Image _background(Size size, int n, double cell, double pad, double gap) {
    final px = (size.width * dpr).round().clamp(16, 4096);
    return _bgCache.putIfAbsent((theme.id, px, n), () {
      if (_bgCache.length > 12) _bgCache.clear();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(px / size.width);
      final outer = RRect.fromRectAndRadius(
        Offset.zero & size,
        Radius.circular(cell * 0.4),
      );
      // Chunky frame: dark outline, light rim, then the coloured tray.
      canvas
        ..drawRRect(outer, Paint()..color = shiftColor(theme.board, -0.22))
        ..drawRRect(
          outer.deflate(pad * 0.18),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color.lerp(
                  theme.board,
                  Colors.white,
                  theme.dark ? 0.32 : 0.72,
                )!,
                Color.lerp(
                  theme.board,
                  Colors.white,
                  theme.dark ? 0.16 : 0.42,
                )!,
              ],
            ).createShader(outer.outerRect),
        )
        ..drawRRect(outer.deflate(pad * 0.62), Paint()..color = theme.board);
      // Empty cells: pressed into the tray (shadow above, light below).
      final radius = Radius.circular(cell * 0.24);
      final shade = shiftColor(theme.board, theme.dark ? -0.06 : -0.09);
      for (var r = 0; r < n; r++) {
        for (var c = 0; c < n; c++) {
          final rect = Rect.fromLTWH(
            pad + c * cell + gap / 2,
            pad + r * cell + gap / 2,
            cell - gap,
            cell - gap,
          );
          final rr = RRect.fromRectAndRadius(rect, radius);
          canvas
            ..drawRRect(rr, Paint()..color = shade)
            ..drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTRB(
                  rect.left + cell * 0.02,
                  rect.top + cell * 0.07,
                  rect.right - cell * 0.02,
                  rect.bottom,
                ),
                radius,
              ),
              Paint()..color = theme.emptyCell,
            );
        }
      }
      return recorder.endRecording().toImageSync(px, px);
    });
  }

  @override
  bool shouldRepaint(BoardPainter old) => true;
}

/// A small faceted gem drawn on top of a block.
void paintGem(Canvas canvas, Rect cell) {
  final c = cell.center;
  final h = cell.height * 0.24, w = cell.width * 0.2;
  final path = Path()
    ..moveTo(c.dx, c.dy - h)
    ..lineTo(c.dx + w, c.dy)
    ..lineTo(c.dx, c.dy + h)
    ..lineTo(c.dx - w, c.dy)
    ..close();
  canvas.drawPath(
    path.shift(Offset(0, cell.height * 0.03)),
    Paint()..color = Colors.black.withValues(alpha: 0.18),
  );
  canvas.drawPath(
    path,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFE6FBFF), Color(0xFF5BC8F5), Color(0xFF2E86DE)],
      ).createShader(Rect.fromCenter(center: c, width: w * 2, height: h * 2)),
  );
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = cell.width * 0.035
      ..color = Colors.white,
  );
}
