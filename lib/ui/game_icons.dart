import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'scenery.dart';

/// The game's own small pictures, drawn in the same toy style as the blocks
/// (instead of flat system icons).
enum GameIcon {
  coin,
  star,
  starEmpty,
  gift,
  wheel,
  target,
  palette,
  map,
  trophy,
}

class GameIconView extends StatelessWidget {
  const GameIconView(this.icon, {super.key, required this.size});
  final GameIcon icon;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _IconPainter(icon)),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.icon);
  final GameIcon icon;
  @override
  void paint(Canvas canvas, Size size) =>
      paintGameIcon(canvas, Offset.zero & size, icon);
  @override
  bool shouldRepaint(_IconPainter old) => old.icon != icon;
}

const _gold = Color(0xFFFFC928), _goldDark = Color(0xFFE08A00);

void paintGameIcon(Canvas canvas, Rect box, GameIcon icon) {
  canvas
    ..save()
    ..translate(box.left, box.top)
    ..scale(box.width / 100);
  final c = canvas;
  Paint fill(Color x) => Paint()..color = x;
  Paint line(Color x, double w) => Paint()
    ..color = x
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;
  RRect rr(double l, double t, double r, double b, double rad) =>
      RRect.fromLTRBR(l, t, r, b, Radius.circular(rad));
  const mid = Offset(50, 50);
  switch (icon) {
    case GameIcon.coin:
      c
        ..drawCircle(const Offset(50, 54), 44, fill(const Color(0xFFB86400)))
        ..drawCircle(const Offset(50, 48), 44, fill(_goldDark))
        ..drawCircle(
          const Offset(50, 48),
          40,
          Paint()
            ..shader = const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFFFFF0A0), _gold, Color(0xFFFFB010)],
            ).createShader(const Rect.fromLTRB(10, 8, 90, 88)),
        )
        ..drawCircle(
          const Offset(50, 48),
          29,
          line(const Color(0xFFF0A000), 4),
        );
      // A smiling block: the coin of this game.
      final stamp = fill(const Color(0xFFC97800));
      c
        ..drawRRect(rr(33, 31, 67, 65, 9), stamp)
        ..drawOval(const Rect.fromLTRB(39.5, 39, 46, 47.5), fill(_gold))
        ..drawOval(const Rect.fromLTRB(54, 39, 60.5, 47.5), fill(_gold))
        ..drawPath(
          Path()
            ..moveTo(42, 53)
            ..quadraticBezierTo(50, 61, 58, 53),
          line(_gold, 3.4),
        );
    case GameIcon.star || GameIcon.starEmpty:
      final on = icon == GameIcon.star;
      final p = starPath(const Offset(50, 52), 44);
      c
        ..drawPath(
          p.shift(const Offset(0, 4)),
          line(on ? const Color(0xFFB86400) : const Color(0x553B2A6B), 12),
        )
        ..drawPath(p, line(on ? _goldDark : const Color(0xFF9A90BE), 11))
        ..drawPath(p, fill(on ? _gold : const Color(0xFFC9C2E0)))
        ..drawPath(p, line(on ? _gold : const Color(0xFFC9C2E0), 5));
      if (on) {
        c.drawPath(
          starPath(const Offset(47, 47), 24),
          fill(const Color(0x99FFF3B0)),
        );
      }
    case GameIcon.gift:
      c
        ..drawRRect(rr(14, 42, 86, 92, 10), fill(const Color(0xFFD62F6D)))
        ..drawRRect(rr(14, 42, 86, 86, 10), fill(const Color(0xFFFF5F9E)))
        ..drawRRect(rr(8, 28, 92, 50, 8), fill(const Color(0xFFFF8FBC)))
        ..drawRect(const Rect.fromLTRB(42, 28, 58, 91), fill(_gold));
      for (final s in const [-1.0, 1.0]) {
        c.drawPath(
          Path()
            ..moveTo(50, 28)
            ..cubicTo(50 + s * 8, 0, 50 + s * 40, 2, 50 + s * 30, 20)
            ..quadraticBezierTo(50 + s * 22, 29, 50, 28),
          line(_gold, 8),
        );
      }
    case GameIcon.wheel:
      const colors = [
        Color(0xFFFF5F9E),
        Color(0xFFFFC928),
        Color(0xFF1FC4B2),
        Color(0xFF8B5CF6),
        Color(0xFFFF9330),
        Color(0xFF3FA9F5),
      ];
      c.drawCircle(const Offset(50, 55), 41, fill(const Color(0xFFB86400)));
      c.drawCircle(const Offset(50, 52), 41, fill(_gold));
      for (var i = 0; i < 6; i++) {
        c.drawArc(
          Rect.fromCircle(center: const Offset(50, 52), radius: 33),
          i * pi / 3,
          pi / 3,
          true,
          fill(colors[i]),
        );
      }
      c
        ..drawCircle(const Offset(50, 52), 11, fill(Colors.white))
        ..drawPath(
          Path()
            ..moveTo(36, 2)
            ..lineTo(64, 2)
            ..lineTo(50, 28)
            ..close(),
          fill(const Color(0xFFE53950)),
        );
    case GameIcon.target:
      for (final (r, col) in const [
        (42.0, Color(0xFFE53950)),
        (31.0, Colors.white),
        (20.0, Color(0xFFE53950)),
        (9.0, _gold),
      ]) {
        c.drawCircle(const Offset(47, 53), r, fill(col));
      }
      c
        ..drawLine(
          const Offset(48, 52),
          const Offset(80, 20),
          line(const Color(0xFF7A4B2A), 7),
        )
        ..drawPath(
          Path()
            ..moveTo(76, 24)
            ..lineTo(77, 8)
            ..lineTo(92, 0)
            ..lineTo(91, 10)
            ..lineTo(100, 9)
            ..lineTo(92, 23)
            ..close(),
          fill(const Color(0xFF1FC4B2)),
        );
    case GameIcon.palette:
      c.drawPath(
        Path()
          ..addOval(const Rect.fromLTRB(6, 16, 94, 90))
          ..addOval(const Rect.fromLTRB(54, 58, 76, 78))
          ..fillType = PathFillType.evenOdd,
        fill(const Color(0xFFFFE2B0)),
      );
      for (final (x, y, col) in const [
        (28.0, 45.0, Color(0xFFFF5F9E)),
        (47.0, 32.0, Color(0xFF3FA9F5)),
        (68.0, 38.0, Color(0xFF43C463)),
        (32.0, 67.0, Color(0xFF8B5CF6)),
      ]) {
        c.drawCircle(Offset(x, y), 9.5, fill(col));
      }
    case GameIcon.map:
      c
        ..drawPath(
          Path()
            ..moveTo(6, 24)
            ..lineTo(35, 12)
            ..lineTo(65, 24)
            ..lineTo(94, 12)
            ..lineTo(94, 78)
            ..lineTo(65, 90)
            ..lineTo(35, 78)
            ..lineTo(6, 90)
            ..close(),
          fill(const Color(0xFFFFF1CC)),
        )
        ..drawPath(
          Path()
            ..moveTo(35, 12)
            ..lineTo(65, 24)
            ..lineTo(65, 90)
            ..lineTo(35, 78)
            ..close(),
          fill(const Color(0xFFF5D998)),
        )
        ..drawPath(
          Path()
            ..moveTo(18, 74)
            ..quadraticBezierTo(38, 74, 42, 56)
            ..quadraticBezierTo(47, 38, 68, 46),
          line(const Color(0xFFE53950), 6),
        )
        ..drawCircle(const Offset(75, 42), 10, fill(const Color(0xFFE53950)));
    case GameIcon.trophy:
      c
        ..drawPath(
          Path()
            ..addOval(const Rect.fromLTRB(6, 16, 40, 52))
            ..addOval(const Rect.fromLTRB(60, 16, 94, 52)),
          line(_goldDark, 8),
        )
        ..drawPath(
          Path()
            ..moveTo(22, 8)
            ..lineTo(78, 8)
            ..quadraticBezierTo(80, 58, 50, 64)
            ..quadraticBezierTo(20, 58, 22, 8)
            ..close(),
          fill(_gold),
        )
        ..drawRect(const Rect.fromLTRB(43, 60, 57, 80), fill(_goldDark))
        ..drawRRect(rr(27, 78, 73, 94, 6), fill(const Color(0xFFB86400)))
        ..drawPath(starPath(mid - const Offset(0, 18), 13), fill(Colors.white));
  }
  canvas.restore();
}
