import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'block_face.dart';

/// Draws the blocks as chunky vinyl toys: a rounded body lit from above, a
/// thick darker base, a soft highlight and fine grain, with small per-tile
/// differences so no two neighbours look machine-identical.
///
/// Each (colour, size, variant) is drawn once into an image and reused, so
/// the board stays smooth even on low-end phones.
class BlockArt {
  static final _cache = <(int, int, int), ui.Image>{};

  /// Number of variations per colour.
  static const variants = 4;

  static Color _shift(Color c, double lightness) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness((hsl.lightness + lightness).clamp(0.0, 1.0))
        .toColor();
  }

  /// Paints one tile filling [rect]. [variant] seeds its small imperfections.
  static void paint(Canvas canvas, Rect rect, Color base, [int variant = 0]) {
    final r = Random(variant * 7919 + base.toARGB32());
    final w = rect.width;
    final color = _shift(base, (r.nextDouble() - 0.5) * 0.03);
    final radius = Radius.circular(w * 0.25);
    final outer = RRect.fromRectAndRadius(rect, radius);
    final lip = w * 0.1;
    final top = RRect.fromRectAndRadius(
      Rect.fromLTRB(rect.left, rect.top, rect.right, rect.bottom - lip),
      radius,
    );
    final warm = Color.lerp(color, const Color(0xFF5A1040), 0.34)!;

    canvas
      ..save()
      ..clipRRect(outer)
      // The base: the toy's thick lower edge.
      ..drawRect(rect, Paint()..color = warm)
      ..drawRRect(
        top,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.5, 1],
            colors: [
              Color.lerp(color, Colors.white, 0.34)!,
              Color.lerp(color, Colors.white, 0.08)!,
              color,
            ],
          ).createShader(top.outerRect),
      );

    // Soft highlight along the top edge.
    final shine = RRect.fromRectAndCorners(
      Rect.fromLTRB(
        rect.left + w * 0.09,
        rect.top + w * 0.06,
        rect.right - w * 0.09,
        rect.top + w * (0.3 + r.nextDouble() * 0.04),
      ),
      topLeft: Radius.circular(w * 0.18),
      topRight: Radius.circular(w * 0.18),
      bottomLeft: Radius.circular(w * 0.12),
      bottomRight: Radius.circular(w * 0.12),
    );
    canvas.drawRRect(
      shine,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.02),
          ],
        ).createShader(shine.outerRect),
    );

    // Grain: a matte, touchable surface instead of plain gradients.
    final speck = Paint();
    final count = (w * w / 26).clamp(30, 600).toInt();
    for (var i = 0; i < count; i++) {
      final dark = r.nextBool();
      speck.color = (dark ? Colors.black : Colors.white).withValues(
        alpha: 0.02 + r.nextDouble() * 0.045,
      );
      final size = w * (0.006 + r.nextDouble() * 0.012);
      canvas.drawRect(
        Rect.fromLTWH(
          rect.left + r.nextDouble() * w,
          rect.top + r.nextDouble() * w,
          size,
          size,
        ),
        speck,
      );
    }
    canvas.restore();

    // Thin darker outline so blocks read crisply on every board.
    canvas.drawRRect(
      outer.deflate(w * 0.01),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.02
        ..color = Color.lerp(
          color,
          const Color(0xFF2A0A2E),
          0.55,
        )!.withValues(alpha: 0.55),
    );
  }

  /// Cached tile image of [color] at [size] logical pixels times [dpr].
  static ui.Image image(
    Color color,
    double size,
    double dpr, [
    int variant = 0,
  ]) {
    final px = (size * dpr).round().clamp(4, 512);
    final v = variant % variants;
    return _cache.putIfAbsent((color.toARGB32(), px, v), () {
      if (_cache.length > 400) _cache.clear();
      final recorder = ui.PictureRecorder();
      paint(
        Canvas(recorder),
        Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()),
        color,
        v,
      );
      return recorder.endRecording().toImageSync(px, px);
    });
  }

  /// Draws a cached tile into [rect] with optional [opacity]. Pass a
  /// [variant] (e.g. from the cell position) so neighbours differ slightly.
  static void draw(
    Canvas canvas,
    Rect rect,
    Color color,
    double dpr, {
    double opacity = 1,
    int variant = 0,
  }) {
    final img = image(color, rect.width, dpr, variant);
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..color = Colors.white.withValues(alpha: opacity.clamp(0, 1));
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      rect,
      paint,
    );
  }

  /// Stable variant for a board cell.
  static int variantFor(int row, int col) =>
      (row * 3 + col * 5 + row * col) % variants;
}

/// A block shape drawn with [BlockArt], used in the tray and while dragging.
class PieceArt extends StatelessWidget {
  const PieceArt({
    super.key,
    required this.cells,
    required this.color,
    required this.cellSize,
    this.opacity = 1,
    this.lift = 1,
    this.face,
    this.look = 0,
    this.mood = FaceMood.awake,
    this.gaze = Offset.zero,
  });

  final List<(int, int)> cells;
  final Color color;
  final double cellSize;
  final double opacity;

  /// Height of the soft shadow under the piece: 0 = none, 1 = resting in the
  /// tray, 2 = picked up.
  final double lift;

  /// The cell with the piece's face, if any, and which character it is.
  final (int, int)? face;
  final int look;
  final FaceMood mood;
  final Offset gaze;

  @override
  Widget build(BuildContext context) {
    var rows = 0, cols = 0;
    for (final (r, c) in cells) {
      if (r + 1 > rows) rows = r + 1;
      if (c + 1 > cols) cols = c + 1;
    }
    return CustomPaint(
      size: Size(cols * cellSize, rows * cellSize),
      painter: _PiecePainter(
        cells,
        color,
        cellSize,
        opacity,
        MediaQuery.devicePixelRatioOf(context),
        lift,
        face,
        look,
        mood,
        gaze,
      ),
    );
  }
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(
    this.cells,
    this.color,
    this.cell,
    this.opacity,
    this.dpr,
    this.lift,
    this.face,
    this.look,
    this.mood,
    this.gaze,
  );

  final List<(int, int)> cells;
  final Color color;
  final double cell;
  final double opacity;
  final double dpr;
  final double lift;
  final (int, int)? face;
  final int look;
  final FaceMood mood;
  final Offset gaze;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = cell * 0.06;
    if (lift > 0) {
      final shadow = Paint()
        ..color = Colors.black.withValues(alpha: (0.08 + 0.05 * lift) * opacity)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.09 * lift);
      for (final (r, c) in cells) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              c * cell + gap / 2,
              r * cell + gap / 2 + cell * 0.1 * lift,
              cell - gap,
              cell - gap,
            ),
            Radius.circular(cell * 0.25),
          ),
          shadow,
        );
      }
    }
    for (final (r, c) in cells) {
      BlockArt.draw(
        canvas,
        Rect.fromLTWH(
          c * cell + gap / 2,
          r * cell + gap / 2,
          cell - gap,
          cell - gap,
        ),
        color,
        dpr,
        opacity: opacity,
        variant: BlockArt.variantFor(r, c),
      );
    }
    if (face case (final r, final c)) {
      BlockFace.draw(
        canvas,
        Rect.fromLTWH(
          c * cell + gap / 2,
          r * cell + gap / 2,
          cell - gap,
          cell - gap,
        ),
        mood,
        dpr,
        look: look,
        gaze: gaze,
        opacity: opacity,
      );
    }
  }

  @override
  bool shouldRepaint(_PiecePainter old) =>
      old.color != color ||
      old.cell != cell ||
      old.opacity != opacity ||
      old.lift != lift ||
      old.face != face ||
      old.look != look ||
      old.mood != mood ||
      old.gaze != gaze ||
      old.cells != cells;
}
