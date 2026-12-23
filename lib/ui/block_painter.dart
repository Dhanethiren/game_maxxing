import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'game_theme.dart';

/// Which sides of a block touch another block. Touching sides are straight,
/// so blocks close up without a gap; free corners stay round.
abstract final class Joins {
  static const none = 0, left = 1, top = 2, right = 4, bottom = 8;

  /// Sides of the cell at [row], [col] where [filled] is true next door.
  static int at(int row, int col, bool Function(int row, int col) filled) =>
      (filled(row, col - 1) ? left : 0) |
      (filled(row - 1, col) ? top : 0) |
      (filled(row, col + 1) ? right : 0) |
      (filled(row + 1, col) ? bottom : 0);
}

/// Draws the blocks: a calm, even face on a slightly deeper base of the same
/// colour. The base is the seam between two blocks, so they fit together
/// without a gap and still read as single blocks.
///
/// Each (colour, size, joins) is drawn once into an image and reused, so the
/// board stays smooth even on low-end phones.
class BlockArt {
  static final _cache = <(int, int, int), ui.Image>{};

  @visibleForTesting
  static int get cached => _cache.length;

  /// Radius of a free corner, as a part of the block's width.
  static const corner = 0.16;

  /// The colour of the seams and the lower edge.
  static Color edge(Color color) =>
      _edges.putIfAbsent(color, () => tone(color, -0.115, 1.12));
  static final _edges = <Color, Color>{};

  /// The shape of a block that fills [rect].
  static RRect outline(Rect rect, int joins) {
    final r = Radius.circular(rect.width * corner);
    Radius at(int a, int b) => joins & (a | b) == 0 ? r : Radius.zero;
    return RRect.fromRectAndCorners(
      rect,
      topLeft: at(Joins.left, Joins.top),
      topRight: at(Joins.right, Joins.top),
      bottomLeft: at(Joins.left, Joins.bottom),
      bottomRight: at(Joins.right, Joins.bottom),
    );
  }

  /// Paints one block that fills [rect] completely.
  static void paint(
    Canvas canvas,
    Rect rect,
    Color color, [
    int joins = Joins.none,
  ]) {
    final w = rect.width;
    canvas.drawRRect(outline(rect, joins), Paint()..color = edge(color));
    final face = RRect.fromRectAndRadius(
      Rect.fromLTRB(
        rect.left + w * 0.03,
        rect.top + w * 0.025,
        rect.right - w * 0.03,
        rect.bottom - w * 0.085,
      ),
      Radius.circular(w * (corner - 0.02)),
    );
    canvas
      ..drawRRect(
        face,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tone(color, 0.045, 0.9), color],
          ).createShader(face.outerRect),
      )
      // Light catches the upper rim.
      ..drawRRect(
        face.deflate(w * 0.014),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.028
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.3],
            colors: [
              Colors.white.withValues(alpha: 0.6),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(face.outerRect),
      );
  }

  /// Cached image of a block [size] logical pixels wide.
  static ui.Image image(
    Color color,
    double size,
    double dpr, [
    int joins = Joins.none,
  ]) {
    final px = (size * dpr).round().clamp(4, 512);
    return _cache.putIfAbsent((color.toARGB32(), px, joins), () {
      if (_cache.length > 600) _cache.clear();
      final recorder = ui.PictureRecorder();
      paint(
        Canvas(recorder),
        Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()),
        color,
        joins,
      );
      return recorder.endRecording().toImageSync(px, px);
    });
  }

  /// Draws a cached block into [rect]. A block that swells or shrinks passes
  /// its normal [size], so every frame reuses the same image.
  static void draw(
    Canvas canvas,
    Rect rect,
    Color color,
    double dpr, {
    double? size,
    double opacity = 1,
    int joins = Joins.none,
  }) {
    final img = image(color, size ?? rect.width, dpr, joins);
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      rect,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: opacity.clamp(0, 1)),
    );
  }

  /// Closes the seam to the right and lower neighbours before the blocks are
  /// drawn: when a cell ends between two pixels, nothing may shine through.
  static void bridge(
    Canvas canvas,
    Rect rect,
    Color color,
    double dpr,
    int joins,
  ) {
    final e = 0.75 / dpr, paint = Paint()..color = edge(color);
    final r = rect.width * corner;
    if (joins & Joins.right != 0) {
      canvas.drawRect(
        Rect.fromLTRB(
          rect.right - e,
          rect.top + r,
          rect.right + e,
          rect.bottom - r,
        ),
        paint,
      );
    }
    if (joins & Joins.bottom != 0) {
      canvas.drawRect(
        Rect.fromLTRB(
          rect.left + r,
          rect.bottom - e,
          rect.right - r,
          rect.bottom + e,
        ),
        paint,
      );
    }
  }
}

/// A block shape drawn with [BlockArt], used in the tray and while dragging.
class PieceArt extends StatelessWidget {
  const PieceArt({
    super.key,
    required this.cells,
    required this.color,
    required this.cellSize,
    this.lift = 1,
  });

  final List<(int, int)> cells;
  final Color color;
  final double cellSize;

  /// Height of the soft shadow under the piece: 0 = none, 1 = resting in the
  /// tray, 2 = picked up.
  final double lift;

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
        MediaQuery.devicePixelRatioOf(context),
        lift,
      ),
    );
  }
}

class _PiecePainter extends CustomPainter {
  _PiecePainter(this.cells, this.color, this.cell, this.dpr, this.lift);

  final List<(int, int)> cells;
  final Color color;
  final double cell;
  final double dpr;
  final double lift;

  @override
  void paint(Canvas canvas, Size size) =>
      paintPiece(canvas, Offset.zero, cells, color, cell, dpr, lift: lift);

  @override
  bool shouldRepaint(_PiecePainter old) =>
      old.color != color ||
      old.cell != cell ||
      old.lift != lift ||
      old.cells != cells;
}

/// Paints a whole piece as one body, its blocks closed up without gaps.
void paintPiece(
  Canvas canvas,
  Offset at,
  List<(int, int)> cells,
  Color color,
  double cell,
  double dpr, {
  double lift = 0,
}) {
  final set = cells.toSet();
  Rect box((int, int) c) =>
      Rect.fromLTWH(at.dx + c.$2 * cell, at.dy + c.$1 * cell, cell, cell);
  int joins((int, int) c) =>
      Joins.at(c.$1, c.$2, (r, k) => set.contains((r, k)));
  if (lift > 0) {
    // One soft shadow for the whole piece.
    final shape = Path();
    for (final c in cells) {
      shape.addRRect(BlockArt.outline(box(c), joins(c)));
    }
    canvas.drawPath(
      shape.shift(Offset(0, cell * 0.1 * lift)),
      Paint()
        ..color = tone(color, -0.42, 0.7).withValues(alpha: 0.15 + 0.05 * lift)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.1 * lift),
    );
  }
  for (final c in cells) {
    BlockArt.bridge(canvas, box(c), color, dpr, joins(c));
  }
  for (final c in cells) {
    BlockArt.draw(canvas, box(c), color, dpr, joins: joins(c));
  }
}
