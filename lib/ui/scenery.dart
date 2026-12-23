import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'game_theme.dart';

/// Paints the world behind a theme: sky, light, clouds and landscape. All
/// shapes, no images, so it is sharp on every screen and adds nothing to the
/// download. Painted once per size and theme.
class SceneryPainter extends CustomPainter {
  SceneryPainter(this.theme, {this.quiet = false});

  final GameTheme theme;

  /// Softer and lower, for behind the board: the puzzle is the main thing.
  final bool quiet;

  late Canvas _c;
  late double w, h, m;

  @override
  void paint(Canvas canvas, Size size) {
    _c = canvas;
    w = size.width;
    h = size.height;
    m = min(size.shortestSide, h * 0.62);
    final all = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(all)
      ..drawRect(all, theme.background.toPaint(all));
    switch (theme.scene) {
      case Scene.islands:
        _islands();
      case Scene.ocean:
        _ocean();
      case Scene.forest:
        _forest();
      case Scene.sunset:
        _sunset();
      case Scene.night:
        _night();
      case Scene.blossom:
        _blossom();
    }
    if (quiet) {
      canvas.drawRect(
        all,
        Paint()
          ..color = Color.lerp(
            theme.backgroundTop,
            theme.backgroundBottom,
            0.5,
          )!.withValues(alpha: 0.38),
      );
    }
    canvas.restore();
  }

  // ------------------------------------------------------------- building kit

  void glow(Offset c, double r, Color color, double alpha) => _c.drawCircle(
    c,
    r,
    Paint()
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: alpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: r)),
  );

  /// Wide rays from [c]: gives the sky some drama without any motion.
  void rays(Offset c, double r, int n, Color color, double alpha) {
    final path = Path();
    for (var i = 0; i < n; i++) {
      final a = (i + 0.15) / n * 2 * pi, b = (i + 0.6) / n * 2 * pi;
      path
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a) * r, c.dy + sin(a) * r)
        ..lineTo(c.dx + cos(b) * r, c.dy + sin(b) * r)
        ..close();
    }
    _c.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  /// A rolling hill line across the screen, filled down to the bottom.
  void hills(
    double y,
    double height,
    double waves,
    double phase,
    Color top,
    Color bottom,
  ) {
    final path = Path()..moveTo(0, h);
    for (var x = 0.0; x <= w + 8; x += 8) {
      path.lineTo(
        x,
        y +
            sin(x / w * waves * 2 * pi + phase) * height * 0.6 +
            sin(x / w * waves * 4.6 * pi + phase * 2.1) * height * 0.25,
      );
    }
    path
      ..lineTo(w, h)
      ..close();
    _c.drawPath(
      path,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(Rect.fromLTRB(0, y - height, w, h)),
    );
  }

  void cloud(double x, double y, double s, [double alpha = 0.9]) =>
      paintCloud(_c, Offset(x, y), s, Colors.white.withValues(alpha: alpha));

  void tree(double x, double y, double s, Color leaf) =>
      paintTree(_c, Offset(x, y), s, leaf);

  // ------------------------------------------------------------------ scenes

  void _islands() {
    final sun = Offset(w * 0.78, h * 0.16);
    rays(sun, h * 0.75, 14, Colors.white, 0.28);
    glow(sun, m * 0.55, const Color(0xFFFFF3C4), 0.95);
    cloud(w * 0.13, h * 0.13, m * 0.2);
    cloud(w * 0.93, h * 0.3, m * 0.17, 0.75);
    cloud(w * 0.02, h * 0.43, m * 0.2, 0.7);
    _island(w * 0.06, h * 0.6, m * 0.17, const Color(0xFF6FD08C));
    _island(w * 0.95, h * 0.52, m * 0.13, const Color(0xFF8BD97F));
    hills(
      h * 0.86,
      m * 0.05,
      1.1,
      0.6,
      const Color(0xFFC9A8FF),
      const Color(0xFFEBC4F7),
    );
    for (var i = 0; i < 7; i++) {
      cloud(w * (i / 6), h * (0.955 + 0.015 * (i % 2)), m * 0.28, 0.95);
    }
  }

  /// A floating island: grass on a pointed rock, with a tree.
  void _island(double x, double y, double s, Color grass) {
    _c.drawPath(
      Path()
        ..moveTo(x - s, y)
        ..quadraticBezierTo(x - s * 0.7, y + s * 0.6, x - s * 0.2, y + s * 0.95)
        ..quadraticBezierTo(
          x + s * 0.05,
          y + s * 1.25,
          x + s * 0.2,
          y + s * 0.9,
        )
        ..quadraticBezierTo(x + s * 0.8, y + s * 0.5, x + s, y)
        ..close(),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFB98A6E), Color(0xFF8A6BB0)],
        ).createShader(Rect.fromLTWH(x - s, y, s * 2, s * 1.2)),
    );
    tree(x + s * 0.35, y - s * 0.1, s * 0.75, grass);
    _c
      ..drawOval(
        Rect.fromCenter(
          center: Offset(x, y + s * 0.07),
          width: s * 2.1,
          height: s * 0.5,
        ),
        Paint()..color = Color.lerp(grass, const Color(0xFF205060), 0.25)!,
      )
      ..drawOval(
        Rect.fromCenter(center: Offset(x, y), width: s * 2.1, height: s * 0.46),
        Paint()..color = grass,
      );
  }

  void _ocean() {
    final sun = Offset(w * 0.24, h * 0.15);
    rays(sun, h * 0.7, 14, Colors.white, 0.3);
    glow(sun, m * 0.5, const Color(0xFFFFF7CF), 0.95);
    cloud(w * 0.85, h * 0.12, m * 0.2);
    cloud(w * 0.03, h * 0.33, m * 0.17, 0.8);
    cloud(w * 0.98, h * 0.44, m * 0.14, 0.7);
    // Palm island on the horizon.
    final x = w * 0.86, y = h * 0.8;
    _c.drawOval(
      Rect.fromCenter(center: Offset(x, y), width: m * 0.5, height: m * 0.13),
      Paint()..color = const Color(0xFFFFE2A0),
    );
    paintPalm(_c, Offset(x, y - m * 0.02), m * 0.26);
    hills(
      h * 0.81,
      m * 0.012,
      3,
      0,
      const Color(0xFF5CCBEF),
      const Color(0xFF38A9E4),
    );
    hills(
      h * 0.87,
      m * 0.018,
      2.4,
      1.7,
      const Color(0xFF45B8EA),
      const Color(0xFF1E8FD8),
    );
    hills(
      h * 0.94,
      m * 0.022,
      2,
      3.6,
      const Color(0xFF2BA0E2),
      const Color(0xFF1272C4),
    );
    final r = Random(4);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = Colors.white.withValues(alpha: 0.55);
    for (var i = 0; i < 12; i++) {
      _c.drawCircle(
        Offset(r.nextDouble() * w, h * (0.86 + r.nextDouble() * 0.13)),
        2 + r.nextDouble() * 6,
        ring,
      );
    }
  }

  void _forest() {
    final sun = Offset(w * 0.5, h * 0.1);
    rays(sun, h * 0.8, 16, const Color(0xFFFFFBD6), 0.5);
    glow(sun, m * 0.6, const Color(0xFFFFFBD6), 0.9);
    cloud(w * 0.1, h * 0.16, m * 0.17, 0.8);
    cloud(w * 0.94, h * 0.2, m * 0.19, 0.8);
    hills(
      h * 0.7,
      m * 0.09,
      1.2,
      0.4,
      const Color(0xFFB7E39A),
      const Color(0xFFCDEBB0),
    );
    for (final (x, y, s) in const [
      (0.03, 0.75, 0.24),
      (0.17, 0.79, 0.18),
      (0.97, 0.74, 0.26),
      (0.84, 0.79, 0.19),
    ]) {
      tree(w * x, h * y, m * s, const Color(0xFF6CC04F));
    }
    hills(
      h * 0.82,
      m * 0.06,
      1.4,
      2.2,
      const Color(0xFF86CF63),
      const Color(0xFF6DBB51),
    );
    for (final (x, y, s) in const [
      (0.02, 0.92, 0.3),
      (0.98, 0.93, 0.32),
      (0.77, 0.9, 0.17),
    ]) {
      tree(w * x, h * y, m * s, const Color(0xFF43A047));
    }
    hills(
      h * 0.93,
      m * 0.035,
      1.6,
      0.9,
      const Color(0xFF5DB548),
      const Color(0xFF3E8E32),
    );
    paintMushroom(_c, Offset(w * 0.2, h * 0.955), m * 0.08);
    paintMushroom(_c, Offset(w * 0.27, h * 0.965), m * 0.055);
  }

  void _sunset() {
    final sun = Offset(w * 0.5, h * 0.72);
    rays(sun, h * 0.9, 18, const Color(0xFFFFE9A8), 0.45);
    glow(sun, m * 0.85, const Color(0xFFFFE08A), 0.75);
    _c.drawCircle(
      sun,
      m * 0.27,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFF0A6), Color(0xFFFF9A4D)],
        ).createShader(Rect.fromCircle(center: sun, radius: m * 0.27)),
    );
    cloud(w * 0.12, h * 0.14, m * 0.21, 0.55);
    cloud(w * 0.9, h * 0.22, m * 0.18, 0.5);
    cloud(w * 0.98, h * 0.5, m * 0.15, 0.4);
    hills(
      h * 0.79,
      m * 0.07,
      1.3,
      0.2,
      const Color(0xFFF58A6B),
      const Color(0xFFEE7C78),
    );
    hills(
      h * 0.86,
      m * 0.05,
      1.1,
      2.5,
      const Color(0xFFDE5F68),
      const Color(0xFFCB4F72),
    );
    hills(
      h * 0.94,
      m * 0.035,
      1.7,
      4.3,
      const Color(0xFFA83F74),
      const Color(0xFF7C2F6B),
    );
    paintCactus(_c, Offset(w * 0.11, h * 0.945), m * 0.17);
    paintCactus(_c, Offset(w * 0.9, h * 0.95), m * 0.12);
  }

  void _night() {
    final r = Random(11);
    for (var i = 0; i < 70; i++) {
      final p = Offset(r.nextDouble() * w, r.nextDouble() * h * 0.8);
      final s = 0.6 + r.nextDouble() * 1.7;
      _c.drawCircle(
        p,
        s,
        Paint()
          ..color = const Color(0xFFFFF1D6)
              .withValues(alpha: 0.35 + r.nextDouble() * 0.6),
      );
    }
    final moon = Offset(w * 0.8, h * 0.15);
    glow(moon, m * 0.5, const Color(0xFFFFE6B8), 0.4);
    _c.drawCircle(moon, m * 0.12, Paint()..color = const Color(0xFFFFEFC9));
    final crater = Paint()..color = const Color(0x33C79A6A);
    _c
      ..drawCircle(moon + Offset(m * 0.035, -m * 0.03), m * 0.025, crater)
      ..drawCircle(moon + Offset(-m * 0.04, m * 0.025), m * 0.032, crater);
    cloud(w * 0.05, h * 0.27, m * 0.2, 0.1);
    cloud(w * 0.97, h * 0.38, m * 0.18, 0.1);
    hills(
      h * 0.82,
      m * 0.07,
      1.2,
      0.9,
      const Color(0xFF6A4785),
      const Color(0xFF573B72),
    );
    for (final (x, y, s) in const [(0.05, 0.86, 0.22), (0.95, 0.85, 0.25)]) {
      paintPine(_c, Offset(w * x, h * y), m * s, const Color(0xFF4A3366));
    }
    hills(
      h * 0.91,
      m * 0.045,
      1.5,
      3.1,
      const Color(0xFF45305F),
      const Color(0xFF33234A),
    );
  }

  void _blossom() {
    final sun = Offset(w * 0.5, h * 0.2);
    rays(sun, h * 0.8, 16, Colors.white, 0.35);
    glow(sun, m * 0.65, Colors.white, 0.8);
    cloud(w * 0.06, h * 0.32, m * 0.16, 0.8);
    cloud(w * 0.95, h * 0.4, m * 0.18, 0.8);
    // A snow-topped mountain.
    final top = Offset(w * 0.5, h * 0.66), base = h * 0.88, half = m * 0.62;
    _c.drawPath(
      Path()
        ..moveTo(top.dx - half, base)
        ..quadraticBezierTo(
          top.dx - m * 0.2,
          h * 0.76,
          top.dx - m * 0.06,
          top.dy,
        )
        ..lineTo(top.dx + m * 0.06, top.dy)
        ..quadraticBezierTo(top.dx + m * 0.2, h * 0.76, top.dx + half, base)
        ..close(),
      Paint()..color = const Color(0xFFB9B4EE),
    );
    _c.drawPath(
      Path()
        ..moveTo(top.dx - m * 0.06, top.dy)
        ..lineTo(top.dx + m * 0.06, top.dy)
        ..lineTo(top.dx + m * 0.135, h * 0.725)
        ..lineTo(top.dx + m * 0.06, h * 0.71)
        ..lineTo(top.dx, h * 0.735)
        ..lineTo(top.dx - m * 0.06, h * 0.71)
        ..lineTo(top.dx - m * 0.135, h * 0.725)
        ..close(),
      Paint()..color = Colors.white,
    );
    hills(
      h * 0.87,
      m * 0.04,
      1.4,
      0.7,
      const Color(0xFFFFB3CF),
      const Color(0xFFFF9FC2),
    );
    for (final (x, y, s) in const [
      (0.04, 0.9, 0.28),
      (0.96, 0.91, 0.3),
      (0.2, 0.92, 0.17),
    ]) {
      tree(w * x, h * y, m * s, const Color(0xFFFF8DB8));
    }
    hills(
      h * 0.94,
      m * 0.03,
      1.7,
      2.4,
      const Color(0xFF9EDB9B),
      const Color(0xFF7CC685),
    );
    final r = Random(8);
    for (var i = 0; i < 26; i++) {
      final p = Offset(r.nextDouble() * w, r.nextDouble() * h);
      final s = m * (0.008 + r.nextDouble() * 0.01);
      _c
        ..save()
        ..translate(p.dx, p.dy)
        ..rotate(r.nextDouble() * pi)
        ..drawOval(
          Rect.fromCenter(center: Offset.zero, width: s * 2.4, height: s * 1.4),
          Paint()..color = const Color(0xFFFF8DB8).withValues(alpha: 0.6),
        )
        ..restore();
    }
  }

  @override
  bool shouldRepaint(SceneryPainter old) =>
      old.theme != theme || old.quiet != quiet;
}

extension on BoxDecoration {
  Paint toPaint(Rect r) => Paint()..shader = gradient!.createShader(r);
}

// ----------------------------------------------------- props (map and scenes)

void paintCloud(Canvas c, Offset at, double s, Color color) {
  // One path, so overlapping puffs don't show through each other.
  final path = Path()..fillType = PathFillType.nonZero;
  for (final (x, y, r) in const [
    (-0.62, 0.06, 0.24),
    (-0.25, -0.12, 0.34),
    (0.2, -0.2, 0.4),
    (0.62, 0.02, 0.27),
  ]) {
    path.addOval(
      Rect.fromCircle(center: at + Offset(x * s, y * s), radius: r * s),
    );
  }
  path.addRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(at.dx - 0.84 * s, at.dy, at.dx + 0.88 * s, at.dy + 0.3 * s),
      Radius.circular(0.15 * s),
    ),
  );
  c.drawPath(path, Paint()..color = color);
}

Color _dark(Color c, [double t = 0.3]) =>
    Color.lerp(c, const Color(0xFF2A1040), t)!;
Color _light(Color c, [double t = 0.3]) => Color.lerp(c, Colors.white, t)!;

void _shadow(Canvas c, Offset at, double width) => c.drawOval(
  Rect.fromCenter(center: at, width: width, height: width * 0.26),
  Paint()..color = const Color(0x2A1E0B3A),
);

/// A round, toy-like tree standing on [at].
void paintTree(Canvas c, Offset at, double s, Color leaf) {
  _shadow(c, at, s * 0.7);
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(
        at.dx - s * 0.06,
        at.dy - s * 0.35,
        at.dx + s * 0.06,
        at.dy,
      ),
      Radius.circular(s * 0.05),
    ),
    Paint()..color = const Color(0xFF8A5A3C),
  );
  final top = at - Offset(0, s * 0.62);
  c
    ..drawCircle(
      top + Offset(0, s * 0.03),
      s * 0.36,
      Paint()..color = _dark(leaf, 0.25),
    )
    ..drawCircle(top, s * 0.34, Paint()..color = leaf)
    ..drawCircle(
      top - Offset(s * 0.1, s * 0.11),
      s * 0.17,
      Paint()..color = _light(leaf, 0.22),
    );
}

void paintPine(Canvas c, Offset at, double s, Color leaf) {
  _shadow(c, at, s * 0.6);
  c.drawRect(
    Rect.fromLTRB(at.dx - s * 0.05, at.dy - s * 0.2, at.dx + s * 0.05, at.dy),
    Paint()..color = const Color(0xFF7A4B33),
  );
  for (final (i, width) in const [(0, 0.34), (1, 0.27), (2, 0.19)]) {
    final y = at.dy - s * (0.14 + i * 0.25);
    c.drawPath(
      Path()
        ..moveTo(at.dx - s * width, y)
        ..quadraticBezierTo(at.dx, y + s * 0.08, at.dx + s * width, y)
        ..lineTo(at.dx, y - s * 0.4)
        ..close(),
      Paint()..color = _light(leaf, i * 0.1),
    );
  }
}

void paintPalm(Canvas c, Offset at, double s) {
  c.drawPath(
    Path()
      ..moveTo(at.dx - s * 0.06, at.dy)
      ..quadraticBezierTo(
        at.dx - s * 0.02,
        at.dy - s * 0.5,
        at.dx + s * 0.12,
        at.dy - s * 0.85,
      )
      ..lineTo(at.dx + s * 0.2, at.dy - s * 0.82)
      ..quadraticBezierTo(
        at.dx + s * 0.08,
        at.dy - s * 0.45,
        at.dx + s * 0.07,
        at.dy,
      )
      ..close(),
    Paint()..color = const Color(0xFFB07A4B),
  );
  final top = at + Offset(s * 0.16, -s * 0.84);
  for (final (i, a) in const [2.75, 3.5, -0.35, 0.35, -1.2].indexed) {
    final end = top + Offset(cos(a) * s * 0.5, sin(a) * s * 0.42 + s * 0.12);
    final mid = Offset.lerp(top, end, 0.5)! - Offset(0, s * 0.2);
    c.drawPath(
      Path()
        ..moveTo(top.dx, top.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy)
        ..quadraticBezierTo(mid.dx, mid.dy + s * 0.2, top.dx, top.dy)
        ..close(),
      Paint()
        ..color = i.isEven ? const Color(0xFF34B56A) : const Color(0xFF53CB7C),
    );
  }
}

void paintMushroom(Canvas c, Offset at, double s) {
  _shadow(c, at, s * 1.1);
  c.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTRB(at.dx - s * 0.2, at.dy - s * 0.6, at.dx + s * 0.2, at.dy),
      Radius.circular(s * 0.16),
    ),
    Paint()..color = const Color(0xFFFFF1DC),
  );
  c.drawPath(
    Path()
      ..moveTo(at.dx - s * 0.58, at.dy - s * 0.48)
      ..quadraticBezierTo(
        at.dx - s * 0.5,
        at.dy - s * 1.15,
        at.dx,
        at.dy - s * 1.15,
      )
      ..quadraticBezierTo(
        at.dx + s * 0.5,
        at.dy - s * 1.15,
        at.dx + s * 0.58,
        at.dy - s * 0.48,
      )
      ..quadraticBezierTo(
        at.dx,
        at.dy - s * 0.32,
        at.dx - s * 0.58,
        at.dy - s * 0.48,
      )
      ..close(),
    Paint()..color = const Color(0xFFF0524F),
  );
  final dot = Paint()..color = Colors.white;
  c
    ..drawCircle(at + Offset(-s * 0.22, -s * 0.78), s * 0.1, dot)
    ..drawCircle(at + Offset(s * 0.2, -s * 0.68), s * 0.08, dot)
    ..drawCircle(at + Offset(s * 0.06, -s * 0.98), s * 0.07, dot);
}

void paintCactus(Canvas c, Offset at, double s) {
  _shadow(c, at, s * 0.7);
  final body = Paint()
    ..color = const Color(0xFF3F9B6B)
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = s * 0.2;
  c
    ..drawLine(at - Offset(0, s * 0.1), at - Offset(0, s * 0.85), body)
    ..drawPath(
      Path()
        ..moveTo(at.dx, at.dy - s * 0.38)
        ..lineTo(at.dx - s * 0.3, at.dy - s * 0.38)
        ..lineTo(at.dx - s * 0.3, at.dy - s * 0.62)
        ..moveTo(at.dx, at.dy - s * 0.28)
        ..lineTo(at.dx + s * 0.28, at.dy - s * 0.28)
        ..lineTo(at.dx + s * 0.28, at.dy - s * 0.5),
      body..strokeWidth = s * 0.14,
    )
    ..drawCircle(
      at - Offset(0, s * 0.97),
      s * 0.08,
      Paint()..color = const Color(0xFFFF7DA8),
    );
}

void paintFlower(Canvas c, Offset at, double s, Color color) {
  for (var i = 0; i < 5; i++) {
    final a = i / 5 * 2 * pi - pi / 2;
    c.drawCircle(
      at + Offset(cos(a), sin(a)) * s * 0.55,
      s * 0.42,
      Paint()..color = color,
    );
  }
  c.drawCircle(at, s * 0.38, Paint()..color = const Color(0xFFFFD84D));
}

void paintRock(Canvas c, Offset at, double s, Color color) {
  _shadow(c, at, s * 1.5);
  c
    ..drawPath(
      Path()
        ..moveTo(at.dx - s * 0.7, at.dy)
        ..quadraticBezierTo(
          at.dx - s * 0.65,
          at.dy - s * 0.75,
          at.dx - s * 0.05,
          at.dy - s * 0.8,
        )
        ..quadraticBezierTo(
          at.dx + s * 0.65,
          at.dy - s * 0.7,
          at.dx + s * 0.7,
          at.dy,
        )
        ..close(),
      Paint()..color = _dark(color, 0.16),
    )
    ..drawOval(
      Rect.fromCenter(
        center: at - Offset(s * 0.12, s * 0.52),
        width: s * 0.8,
        height: s * 0.42,
      ),
      Paint()..color = _light(color, 0.25),
    );
}

void paintSnowman(Canvas c, Offset at, double s) {
  _shadow(c, at, s * 0.9);
  final white = Paint()..color = Colors.white;
  final edge = Paint()..color = const Color(0xFFC9DDF5);
  for (final (y, r) in const [(0.3, 0.34), (0.8, 0.24)]) {
    c
      ..drawCircle(at - Offset(0, s * (y - 0.03)), s * r, edge)
      ..drawCircle(at - Offset(0, s * y), s * (r - 0.02), white);
  }
  final ink = Paint()..color = const Color(0xFF2B1533);
  c
    ..drawCircle(at + Offset(-s * 0.08, -s * 0.85), s * 0.03, ink)
    ..drawCircle(at + Offset(s * 0.08, -s * 0.85), s * 0.03, ink)
    ..drawOval(
      Rect.fromCenter(
        center: at - Offset(0, s * 0.77),
        width: s * 0.1,
        height: s * 0.06,
      ),
      Paint()..color = const Color(0xFFFF8E3C),
    )
    ..drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: at - Offset(0, s * 0.59),
          width: s * 0.4,
          height: s * 0.1,
        ),
        Radius.circular(s * 0.05),
      ),
      Paint()..color = const Color(0xFFF0524F),
    );
}

void paintStar(Canvas c, Offset at, double r, Paint paint) =>
    c.drawPath(starPath(at, r), paint);

/// A plump five-pointed star.
Path starPath(Offset at, double r) {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final a = -pi / 2 + i * pi / 5;
    final p = at + Offset(cos(a), sin(a)) * (i.isEven ? r : r * 0.52);
    i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
  }
  return path..close();
}
