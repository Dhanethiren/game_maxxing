import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'game_theme.dart';

class _Particle {
  _Particle(
    this.pos,
    this.vel,
    this.color,
    this.size,
    this.life, {
    this.spin = 0,
    this.floats = false,
    this.age = 0,
  });
  Offset pos;
  Offset vel;
  final Color color;
  final double size;
  final double life;
  final double spin;

  /// Drifts upwards like a spark instead of falling like a crumb.
  final bool floats;

  /// Below zero it still waits for its turn.
  double age;
}

/// What a floating word looks like at one moment; [up] is in its own heights.
typedef _Look = ({double scale, double opacity, double up});

class _Word {
  _Word(this.text, this.sticker, this.pos, this.life, this.look);
  final String text;
  final Sticker sticker;
  final Offset pos;
  final double life;
  final _Look Function(double t) look;
  double age = 0;

  /// Goes to 0 quickly when something else takes its place.
  double stay = 1;
  bool leaving = false;

  bool get done => age >= life || stay <= 0;
}

/// Lightweight particles, floating "+score" texts and words of praise, drawn
/// above the board. Particle counts are capped so low-end phones stay smooth.
class EffectsController extends ChangeNotifier {
  final _particles = <_Particle>[];
  final _points = <_Word>[];
  final _praise = <_Word>[];
  final _random = Random();
  static const maxParticles = 160;

  bool get isIdle => _particles.isEmpty && _points.isEmpty && _praise.isEmpty;

  /// The words of praise on the screen right now.
  @visibleForTesting
  Iterable<String> get words => _praise.map((w) => w.text);

  /// Burst of small blocks flying out from [center] in [color].
  void burst(Offset center, Color color, {int count = 4, double speed = 220}) {
    for (var i = 0; i < count && _particles.length < maxParticles; i++) {
      final angle = _random.nextDouble() * 2 * pi;
      final v = speed * (0.4 + _random.nextDouble() * 0.8);
      _particles.add(
        _Particle(
          center,
          Offset(cos(angle) * v, sin(angle) * v - speed * 0.6),
          color,
          5 + _random.nextDouble() * 6,
          0.55 + _random.nextDouble() * 0.4,
          spin: (_random.nextDouble() - 0.5) * 10,
        ),
      );
    }
    notifyListeners();
  }

  /// Sparks that leave the block at [center] after [delay] and float up,
  /// slower and slower. [cell] is the size of the block.
  void sparks(
    Offset center,
    Color color,
    double cell, {
    int count = 2,
    Duration delay = Duration.zero,
  }) {
    double spread() => _random.nextDouble() - 0.5;
    for (var i = 0; i < count && _particles.length < maxParticles; i++) {
      _particles.add(
        _Particle(
          center + Offset(spread(), spread()) * cell * 0.8,
          Offset(spread() * 1.6, -1.6 - 2.4 * _random.nextDouble()) * cell,
          color,
          cell * (0.12 + 0.14 * _random.nextDouble()),
          0.7 + _random.nextDouble() * 0.5,
          floats: true,
          age: -delay.inMicroseconds / 1e6 - _random.nextDouble() * 0.12,
        ),
      );
    }
    notifyListeners();
  }

  /// How far the points float up, in their own heights.
  static const rise = 1.2;

  /// Points that pop up at [center] and float away.
  void points(Sticker sticker, Offset center) {
    _points.add(
      _Word(
        '',
        sticker,
        center,
        1,
        (t) => (
          scale: t < 0.15 ? 0.7 + t / 0.15 * 0.3 : 1,
          opacity: t < 0.7 ? 1 : (1 - t) / 0.3,
          up: Curves.easeOut.transform(t) * rise,
        ),
      ),
    );
    notifyListeners();
  }

  /// A word of praise around [center]; an earlier one makes room. It pops
  /// in. A [calm] one comes and goes softly, as part of the long wave of a
  /// big clear. A [still] one doesn't move at all.
  void praise(
    String text,
    Sticker sticker,
    Offset center, {
    bool calm = false,
    bool still = false,
  }) {
    endPraise();
    double part(double t, double from, double to) =>
        ((t - from) / (to - from)).clamp(0.0, 1.0);
    const soft = Curves.easeInOutSine;
    _praise.add(
      _Word(text, sticker, center, calm ? 1.4 : 1.15, (t) {
        final opacity = calm
            ? soft.transform(part(t, 0.03, 0.22)) *
                  (1 - soft.transform(part(t, 0.68, 1)))
            : min(part(t, 0, 0.1), 1 - part(t, 0.72, 1));
        if (still) return (scale: 1, opacity: opacity, up: 0);
        return (
          scale: calm
              ? 0.86 + 0.14 * Curves.easeOutCubic.transform(part(t, 0.03, 0.45))
              : 0.7 + 0.3 * Curves.easeOutBack.transform(part(t, 0, 0.28)),
          opacity: opacity,
          up: 0.2 * (calm ? Curves.easeOutSine.transform(t) * 2 - 1 : t),
        );
      }),
    );
    notifyListeners();
  }

  /// The praise fades away quickly.
  void endPraise() {
    for (final w in _praise) {
      w.leaving = true;
    }
  }

  void tick(double dt) {
    if (isIdle) return;
    for (final p in _particles) {
      p.age += dt;
      if (p.age <= 0) continue;
      p.vel = p.floats ? p.vel * exp(-1.8 * dt) : p.vel + Offset(0, 900 * dt);
      p.pos += p.vel * dt;
    }
    _particles.removeWhere((p) => p.age >= p.life);
    for (final words in [_points, _praise]) {
      for (final w in words) {
        w.age += dt;
        if (w.leaving) w.stay -= dt / 0.12;
        if (w.done) w.sticker.dispose();
      }
      words.removeWhere((w) => w.done);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    for (final w in [..._points, ..._praise]) {
      w.sticker.dispose();
    }
    super.dispose();
  }
}

/// Paints an [EffectsController]; runs its own ticker only while busy.
class EffectsLayer extends StatefulWidget {
  const EffectsLayer({super.key, required this.controller});

  final EffectsController controller;

  /// Draws the sparks of this [color] ahead of time, so that no frame of a
  /// clear has to.
  static void prewarm(Color color) => _EffectsPainter._spark(color);

  @override
  State<EffectsLayer> createState() => _EffectsLayerState();
}

class _EffectsLayerState extends State<EffectsLayer>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_wake);
  }

  void _wake() {
    if (!_ticker.isActive && !widget.controller.isIdle) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = _last == Duration.zero
        ? 1 / 60
        : (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    widget.controller.tick(dt.clamp(0, 0.05));
    if (widget.controller.isIdle) _ticker.stop();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_wake);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        painter: _EffectsPainter(widget.controller),
        size: Size.infinite,
      ),
    ),
  );
}

class _EffectsPainter extends CustomPainter {
  _EffectsPainter(this.c) : super(repaint: c);
  final EffectsController c;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..filterQuality = FilterQuality.medium;
    for (final p in c._particles) {
      if (p.age <= 0) continue;
      final t = p.age / p.life;
      if (p.floats) {
        // Fades in, and out again for most of its life.
        paint.color = Colors.white.withValues(
          alpha: min(1, t / 0.15) * (1 - t),
        );
        canvas.drawImageRect(
          _spark(p.color),
          const Rect.fromLTWH(0, 0, _sparkSize, _sparkSize),
          Rect.fromCircle(center: p.pos, radius: p.size * (1 - t * 0.5)),
          paint,
        );
        continue;
      }
      paint.color = p.color.withValues(alpha: (1 - t).clamp(0, 1));
      final s = p.size * (1 - t * 0.6);
      canvas
        ..save()
        ..translate(p.pos.dx, p.pos.dy)
        ..rotate(p.age * p.spin)
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: s, height: s),
            Radius.circular(s * 0.3),
          ),
          paint,
        )
        ..restore();
    }
    for (final w in c._points.followedBy(c._praise)) {
      final look = w.look(min(1, w.age / w.life));
      w.sticker.paint(
        canvas,
        w.pos.translate(0, -look.up * w.sticker.size.height),
        scale: look.scale,
        opacity: look.opacity * w.stay,
      );
    }
  }

  @override
  bool shouldRepaint(_EffectsPainter old) => true;

  static const _sparkSize = 48.0;
  static final _sparks = <Color, ui.Image>{};

  /// A dot of light with a soft edge. Drawn once for each colour.
  static ui.Image _spark(Color color) => _sparks.putIfAbsent(color, () {
    final recorder = ui.PictureRecorder();
    const box = Rect.fromLTWH(0, 0, _sparkSize, _sparkSize);
    Canvas(recorder).drawRect(
      box,
      Paint()
        ..shader = RadialGradient(
          colors: [
            for (final a in const [1.0, 1.0, 0.3, 0.0])
              color.withValues(alpha: a),
          ],
          stops: const [0, 0.36, 0.5, 1],
        ).createShader(box),
    );
    return recorder.endRecording().toImageSync(
      _sparkSize.toInt(),
      _sparkSize.toInt(),
    );
  });
}

/// Lettering that reads well on any block: a colour on a soft white rim.
///
/// It is drawn once into a picture. Moving, growing and fading a picture
/// costs next to nothing, while new text in every frame makes slow phones
/// stutter.
class Sticker {
  /// One or more [lines] of text, each with its font size. They shrink
  /// together to fit into [maxWidth].
  Sticker(
    List<(String text, double fontSize)> lines,
    Color color,
    this._dpr, {
    double maxWidth = double.infinity,
  }) {
    TextPainter letters(double scale, {required bool rim}) => TextPainter(
      text: TextSpan(
        children: [
          for (final (i, (text, fontSize)) in lines.indexed)
            TextSpan(
              text: i == 0 ? text : '\n$text',
              style: _style(fontSize * scale, color, rim),
            ),
        ],
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();

    var fill = letters(1, rim: false);
    // Room for the rim around the letters.
    final margin = lines.first.$2 * 0.16;
    final room = maxWidth - 2 * margin;
    var scale = 1.0;
    if (fill.width > room) {
      scale = room / fill.width;
      fill.dispose();
      fill = letters(scale, rim: false);
    }
    size = Size(fill.width + 2 * margin, fill.height + 2 * margin);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_dpr);
    final at = Offset(margin, margin);
    letters(scale, rim: true)
      ..paint(canvas, at)
      ..dispose();
    fill
      ..paint(canvas, at)
      ..dispose();
    final picture = recorder.endRecording();
    _image = picture.toImageSync(
      (size.width * _dpr).ceil(),
      (size.height * _dpr).ceil(),
    );
    picture.dispose();
  }

  final double _dpr;
  late final Size size;
  late final ui.Image _image;

  void paint(
    Canvas canvas,
    Offset center, {
    double scale = 1,
    double opacity = 1,
  }) {
    if (opacity <= 0) return;
    final (w, h) = (_image.width.toDouble(), _image.height.toDouble());
    canvas.drawImageRect(
      _image,
      Rect.fromLTWH(0, 0, w, h),
      Rect.fromCenter(
        center: center,
        width: w / _dpr * scale,
        height: h / _dpr * scale,
      ),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: opacity.clamp(0, 1)),
    );
  }

  void dispose() => _image.dispose();

  static TextStyle _style(double fontSize, Color color, bool rim) => TextStyle(
    fontFamily: GameFont.family,
    fontSize: fontSize,
    height: 1.15,
    fontWeight: FontWeight.w700,
    color: rim ? null : color,
    foreground: rim
        ? (Paint()
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = fontSize * 0.27
            ..color = Colors.white)
        : null,
  );
}
