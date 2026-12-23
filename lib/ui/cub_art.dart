import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// What a cub is doing. Cubs are awake while you hold them, fall asleep where
/// you put them down, and cheer when their line is cleared.
enum CubMood { awake, blink, asleep, joy }

/// The game's characters: blocks that are little bear cubs. Drawn in code
/// from one design (body box 100 x 100), so they are sharp at every size.
/// The app icon is the same design (tool/icon/cub.js).
abstract final class CubArt {
  /// The mascot's own colour, the same in every theme and in the app icon.
  static const hero = Color(0xFFFFB82B);

  static const _ink = Color(0xFF2B1533);

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  /// The two round ears, drawn before the body and sticking out above it.
  static void ears(Canvas canvas, Rect body, Color color) {
    final u = body.width / 100;
    final side = _mix(color, const Color(0xFF5A1040), 0.26);
    final inner = _mix(const Color(0xFFFF9EC0), color, 0.25);
    for (final x in const [18.0, 82.0]) {
      final c = body.topLeft + Offset(x * u, 5 * u);
      canvas
        ..drawCircle(c + Offset(0, 1.5 * u), 16 * u, Paint()..color = side)
        ..drawCircle(
          c,
          14.6 * u,
          Paint()..color = _mix(color, Colors.white, 0.28),
        )
        ..drawCircle(c + Offset(0, 2 * u), 8 * u, Paint()..color = inner);
    }
  }

  /// Eyes, muzzle, nose, mouth and cheeks on a block filling [body].
  static void face(Canvas canvas, Rect body, CubMood mood) {
    canvas
      ..save()
      ..translate(body.left, body.top)
      ..scale(body.width / 100);
    final ink = Paint()..color = _ink;
    Paint line(double w) => Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    void oval(double x, double y, double rx, double ry, Paint p) =>
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
          p,
        );

    final cheek = Paint()..color = const Color(0x80FF5F86);
    oval(15.5, 62, 8, 5.4, cheek);
    oval(84.5, 62, 8, 5.4, cheek);
    oval(50, 64, 19, 16, Paint()..color = const Color(0xFFFFF3DE));

    // Mouth.
    if (mood == CubMood.asleep) {
      canvas.drawPath(
        Path()
          ..moveTo(44.5, 67)
          ..quadraticBezierTo(50, 71.5, 55.5, 67),
        line(3),
      );
    } else {
      final big = mood == CubMood.joy ? 2.0 : 0.0;
      canvas.drawPath(
        Path()
          ..moveTo(41.5 - big, 64)
          ..quadraticBezierTo(50, 67, 58.5 + big, 64)
          ..quadraticBezierTo(58 + big, 78 + big, 50, 78 + big)
          ..quadraticBezierTo(42 - big, 78 + big, 41.5 - big, 64)
          ..close(),
        Paint()..color = const Color(0xFF7A1F3D),
      );
      oval(50, 75 + big, 5.2, 3, Paint()..color = const Color(0xFFFF7D93));
    }
    // Nose.
    canvas.drawPath(
      Path()
        ..moveTo(43, 55.5)
        ..quadraticBezierTo(50, 51.5, 57, 55.5)
        ..quadraticBezierTo(57.5, 59.5, 50, 63.5)
        ..quadraticBezierTo(42.5, 59.5, 43, 55.5)
        ..close(),
      ink,
    );
    // Eyes.
    for (final x in const [28.0, 72.0]) {
      switch (mood) {
        case CubMood.awake:
          oval(x, 45, 9.6, 11.6, ink);
          canvas
            ..drawCircle(
              Offset(x + 3.2, 40.2),
              4,
              Paint()..color = Colors.white,
            )
            ..drawCircle(
              Offset(x - 3, 50),
              2.1,
              Paint()..color = const Color(0xD9FFFFFF),
            );
        case CubMood.blink || CubMood.asleep:
          canvas.drawPath(
            Path()
              ..moveTo(x - 9, 46)
              ..quadraticBezierTo(x, 54.5, x + 9, 46),
            line(4.4),
          );
        case CubMood.joy:
          canvas.drawPath(
            Path()
              ..moveTo(x - 9.5, 49)
              ..quadraticBezierTo(x, 35, x + 9.5, 49),
            line(5),
          );
      }
    }
    canvas.restore();
  }

  static final _faces = <(CubMood, int), ui.Image>{};

  /// [face] from a cached image: cheap enough for a board full of cubs.
  static void drawFace(
    Canvas canvas,
    Rect body,
    CubMood mood,
    double dpr, {
    double opacity = 1,
  }) {
    if (body.width < 2) return;
    // Rounded to 8 px steps: tiles that shrink or bounce reuse one image.
    final px = ((body.width * dpr / 8).ceil() * 8).clamp(16, 512);
    final img = _faces.putIfAbsent((mood, px), () {
      if (_faces.length > 60) _faces.clear();
      final rec = ui.PictureRecorder();
      face(Canvas(rec), Offset.zero & Size.square(px.toDouble()), mood);
      return rec.endRecording().toImageSync(px, px);
    });
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()),
      body,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: opacity.clamp(0, 1)),
    );
  }
}

/// Calls [builder] with true for a moment every few seconds. Uses a timer, so
/// nothing is redrawn between two blinks.
class Blinking extends StatefulWidget {
  const Blinking({super.key, required this.builder, this.offset = 0});

  final Widget Function(BuildContext context, bool closed) builder;

  /// Shifts the rhythm so neighbours don't blink together.
  final int offset;

  @override
  State<Blinking> createState() => _BlinkingState();
}

class _BlinkingState extends State<Blinking> {
  Timer? _timer;
  bool _closed = false;
  late final _random = Random(widget.offset * 31 + 7);

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    _timer = Timer(
      Duration(milliseconds: _closed ? 130 : 2200 + _random.nextInt(2600)),
      () {
        // Off screen (a dialog's or another page's turn): keep still.
        if (TickerMode.valuesOf(context).enabled || _closed) {
          setState(() => _closed = !_closed);
        }
        _next();
      },
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _closed);
}
