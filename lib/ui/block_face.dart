import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// What a block feels. Blocks are awake most of the time, cheer when their
/// line is cleared, look sad when they fit nowhere and doze in the pause menu.
enum FaceMood { awake, blink, asleep, joy, sad }

/// The faces that make the blocks alive. Every colour has its own character
/// ([look] = the colour's index): eyes, mouth and little details differ.
/// Drawn in code from one design (body box 100 x 100), so they are sharp at
/// every size. The app icon uses the same design (tool/icon/block.js).
abstract final class BlockFace {
  /// The mascot's own colour, the same in every theme and in the app icon.
  static const hero = Color(0xFFFFB82B);
  static const heroLook = 5;

  /// Number of different characters.
  static const looks = 7;

  static const _ink = Color(0xFF2B1533);
  static const _mouth = Color(0xFF7A1F3D);
  static const _tongue = Color(0xFFFF7D93);

  /// Eye centres and sizes: (x, y, rx, ry) left and right.
  static List<(double, double, double, double)> _eyes(int look) =>
      switch (look) {
        2 => const [(33, 45, 11, 12.5), (67, 45, 11, 12.5)],
        4 => const [(30, 45, 13, 13), (70, 45, 13, 13)],
        6 => const [(32, 43, 14, 15.5), (69, 46, 11, 12)],
        _ => const [(30.5, 44, 13, 14.5), (69.5, 44, 13, 14.5)],
      };

  /// The relaxed character's eyelids cover the eyes down to this height.
  static const _lid = 39.5;

  static void _oval(
    Canvas canvas,
    double x,
    double y,
    double rx,
    double ry,
    Paint p,
  ) => canvas.drawOval(
    Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
    p,
  );

  static Paint _line(double w, [Color color = _ink]) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  /// Everything but the pupils, in the 100 x 100 box.
  static void _base(Canvas canvas, FaceMood mood, int look) {
    void curve(
      double x1,
      double y1,
      double x2,
      double y2,
      double x3,
      double y3,
      double w,
    ) => canvas.drawPath(
      Path()
        ..moveTo(x1, y1)
        ..quadraticBezierTo(x2, y2, x3, y3),
      _line(w),
    );
    void open(double half, double top, double depth) {
      final shape = Path()
        ..moveTo(50 - half, top)
        ..quadraticBezierTo(50, top + 3, 50 + half, top)
        ..quadraticBezierTo(50 + half, top + depth, 50, top + depth)
        ..quadraticBezierTo(50 - half, top + depth, 50 - half, top)
        ..close();
      canvas
        ..save()
        ..clipPath(shape)
        ..drawPath(shape, Paint()..color = _mouth);
      _oval(
        canvas,
        50,
        top + depth,
        half * 0.72,
        depth * 0.42,
        Paint()..color = _tongue,
      );
      canvas.restore();
    }

    final cheek = Paint()..color = const Color(0x73FF5F86);
    _oval(canvas, 13.5, 63, 7.5, 5, cheek);
    _oval(canvas, 86.5, 63, 7.5, 5, cheek);
    if (look == 2) {
      final dot = Paint()..color = const Color(0x59501030);
      for (final (x, y) in const [
        (18.0, 72.0),
        (25.0, 69.0),
        (75.0, 69.0),
        (82.0, 72.0),
      ]) {
        canvas.drawCircle(Offset(x, y), 1.7, dot);
      }
    }

    // Mouth.
    switch (mood) {
      case FaceMood.asleep:
        curve(44, 69, 50, 73.5, 56, 69, 3.4);
      case FaceMood.sad:
        curve(41, 75, 50, 66, 59, 75, 4);
      case FaceMood.joy:
        open(15, 62, 21);
        if (look == 1) _tooth(canvas, 50, 63.5);
      case FaceMood.awake || FaceMood.blink:
        switch (look) {
          case 1:
            curve(37, 65, 50, 76, 63, 65, 4);
            _tooth(canvas, 55, 69.5);
          case 2:
            _oval(canvas, 50, 69, 5.2, 6, Paint()..color = _mouth);
          case 3:
            open(8, 64, 12);
          case 4:
            curve(41, 70, 53, 74, 61, 65, 4);
          case 5:
            open(12, 62.5, 18);
          case 6:
            _oval(canvas, 56, 72.5, 4.8, 6, Paint()..color = _tongue);
            curve(38, 66, 50, 74, 62, 66, 4);
          default:
            curve(39, 66, 50, 76, 61, 66, 4);
        }
    }

    // Eyes.
    for (final (x, y, rx, ry) in _eyes(look)) {
      final outer = x < 50 ? -1.0 : 1.0;
      switch (mood) {
        case FaceMood.awake || FaceMood.sad:
          canvas.save();
          if (look == 4) {
            canvas.clipRect(const Rect.fromLTRB(0, _lid, 100, 100));
          }
          _oval(
            canvas,
            x,
            y + 1.6,
            rx + 1.6,
            ry + 1.4,
            Paint()..color = const Color(0x40320A32),
          );
          _oval(canvas, x, y, rx, ry, Paint()..color = Colors.white);
          canvas.restore();
          if (look == 4) {
            canvas.drawLine(
              Offset(x - rx - 0.5, _lid),
              Offset(x + rx + 0.5, _lid),
              _line(4),
            );
          }
          if (mood == FaceMood.sad) {
            canvas.drawLine(
              Offset(x + outer * 10, 27.5),
              Offset(x - outer * 7, 21.5),
              _line(4),
            );
          } else if (look == 3) {
            for (final (dx, dy) in const [(10.0, -9.5), (12.8, -4.5)]) {
              canvas.drawLine(
                Offset(x + outer * dx, y + dy),
                Offset(x + outer * (dx + 5), y + dy - 4),
                _line(3.2),
              );
            }
          }
        case FaceMood.blink || FaceMood.asleep:
          curve(x - 9.5, y + 1, x, y + 10, x + 9.5, y + 1, 4.6);
        case FaceMood.joy:
          curve(x - 10, y + 5, x, y - 10, x + 10, y + 5, 5.2);
      }
    }
  }

  static void _tooth(Canvas canvas, double x, double y) => canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(x - 3.2, y, 6.4, 6.2),
      const Radius.circular(1.8),
    ),
    Paint()..color = Colors.white,
  );

  static void _pupils(Canvas canvas, int look, Offset gaze, double opacity) {
    final ink = Paint()..color = _ink.withValues(alpha: opacity);
    final light = Paint()..color = Colors.white.withValues(alpha: opacity);
    if (look == 4) {
      canvas
        ..save()
        ..clipRect(const Rect.fromLTRB(0, _lid, 100, 100));
    }
    for (final (x, y, rx, ry) in _eyes(look)) {
      final r = rx * 0.72;
      // Turned slightly inwards, so the block looks at you, not past you.
      final c = Offset(
        x + (x < 50 ? 1.2 : -1.2) + gaze.dx * (rx - r) * 1.15,
        y + 0.8 + gaze.dy * (ry - r) * 0.95,
      );
      canvas
        ..drawCircle(c, r, ink)
        ..drawCircle(c + Offset(r * 0.34, -r * 0.38), r * 0.36, light)
        ..drawCircle(c + Offset(-r * 0.36, r * 0.4), r * 0.17, light);
    }
    if (look == 4) canvas.restore();
  }

  static final _faces = <(FaceMood, int, int), ui.Image>{};

  /// Draws the face on a block filling [body]. The face itself is a cached
  /// image and only the pupils are drawn fresh, so a board full of blocks
  /// that follow your finger stays cheap. [gaze] is where it looks: a vector
  /// of length 0..1.
  static void draw(
    Canvas canvas,
    Rect body,
    FaceMood mood,
    double dpr, {
    required int look,
    Offset gaze = Offset.zero,
    double opacity = 1,
  }) {
    if (body.width < 2) return;
    final alpha = opacity.clamp(0.0, 1.0);
    // Rounded to 8 px steps: tiles that shrink or bounce reuse one image.
    final px = ((body.width * dpr / 8).ceil() * 8).clamp(16, 512);
    final img = _faces.putIfAbsent((mood, look, px), () {
      if (_faces.length > 160) _faces.clear();
      final rec = ui.PictureRecorder();
      _base(Canvas(rec)..scale(px / 100), mood, look);
      return rec.endRecording().toImageSync(px, px);
    });
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, px.toDouble(), px.toDouble()),
      body,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: alpha),
    );
    if (mood != FaceMood.awake && mood != FaceMood.sad) return;
    canvas
      ..save()
      ..translate(body.left, body.top)
      ..scale(body.width / 100, body.height / 100);
    _pupils(canvas, look, gaze, alpha);
    canvas.restore();
  }

  /// The direction from [from] to [to], shorter when it is close by.
  static Offset gazeTo(Offset from, Offset to, double reach) {
    final d = to - from;
    final length = d.distance;
    return length < 1 ? Offset.zero : d / length * min(1, length / reach);
  }
}

/// Makes a block blink and glance around now and then. Uses a timer, so
/// nothing is redrawn between two movements.
class Living extends StatefulWidget {
  const Living({super.key, required this.builder, this.offset = 0});

  final Widget Function(BuildContext context, bool closed, Offset gaze) builder;

  /// Shifts the rhythm so neighbours don't blink together.
  final int offset;

  @override
  State<Living> createState() => _LivingState();
}

class _LivingState extends State<Living> {
  Timer? _timer;
  bool _closed = false;
  Offset _gaze = Offset.zero;
  late final _random = Random(widget.offset * 31 + 7);

  @override
  void initState() {
    super.initState();
    _next();
  }

  void _next() {
    _timer = Timer(
      Duration(milliseconds: _closed ? 130 : 1300 + _random.nextInt(2300)),
      () {
        // Off screen (a dialog's or another page's turn): keep still.
        if (TickerMode.valuesOf(context).enabled || _closed) {
          setState(() {
            if (_closed || _random.nextDouble() < 0.6) {
              _closed = !_closed;
            } else if (_gaze != Offset.zero) {
              _gaze = Offset.zero;
            } else {
              _gaze = Offset.fromDirection(_random.nextDouble() * 2 * pi, 0.9);
            }
          });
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
  Widget build(BuildContext context) => widget.builder(context, _closed, _gaze);
}
