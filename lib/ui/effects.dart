import 'dart:math';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'game_theme.dart';

class _Particle {
  _Particle(this.pos, this.vel, this.color, this.size, this.life, this.spin);
  Offset pos;
  Offset vel;
  final Color color;
  final double size;
  final double life;
  final double spin;
  double age = 0;
}

class _FloatingText {
  _FloatingText(this.text, this.pos, this.color, this.fontSize);
  final String text;
  final Offset pos;
  final Color color;
  final double fontSize;
  double age = 0;
  static const life = 1.0;
}

class _Ring {
  _Ring(this.center, this.radius, this.color);
  final Offset center;
  final double radius;
  final Color color;
  double age = 0;
  static const life = 0.5;
}

/// Lightweight particle bursts, rings and floating "+score" texts drawn above
/// the board. Particle counts are capped so low-end phones stay smooth.
class EffectsController extends ChangeNotifier {
  final _particles = <_Particle>[];
  final _texts = <_FloatingText>[];
  final _rings = <_Ring>[];
  final _random = Random();
  static const maxParticles = 160;

  bool get isIdle => _particles.isEmpty && _texts.isEmpty && _rings.isEmpty;

  /// Burst of small blocks flying out from [center] in [color]. A [spread]
  /// lets them start anywhere on an area of that size.
  void burst(
    Offset center,
    Color color, {
    int count = 4,
    double speed = 220,
    Size spread = Size.zero,
  }) {
    for (var i = 0; i < count && _particles.length < maxParticles; i++) {
      final from = Offset(
        (_random.nextDouble() - 0.5) * spread.width,
        (_random.nextDouble() - 0.5) * spread.height,
      );
      // From an area they fly outwards, from a point in every direction.
      final angle = from.distance > 1
          ? from.direction + (_random.nextDouble() - 0.5) * 1.2
          : _random.nextDouble() * 2 * pi;
      final v = speed * (0.4 + _random.nextDouble() * 0.8);
      _particles.add(
        _Particle(
          center + from,
          Offset(cos(angle) * v, sin(angle) * v - speed * 0.6),
          color,
          5 + _random.nextDouble() * 6,
          0.55 + _random.nextDouble() * 0.4,
          (_random.nextDouble() - 0.5) * 10,
        ),
      );
    }
    notifyListeners();
  }

  /// A ring of [color] that runs outwards to [radius].
  void ring(Offset center, double radius, Color color) {
    _rings.add(_Ring(center, radius, color));
    notifyListeners();
  }

  void floatText(String text, Offset pos, Color color, double fontSize) {
    _texts.add(_FloatingText(text, pos, color, fontSize));
    notifyListeners();
  }

  void tick(double dt) {
    if (isIdle) return;
    for (final p in _particles) {
      p.age += dt;
      p.vel += Offset(0, 900 * dt);
      p.pos += p.vel * dt;
    }
    _particles.removeWhere((p) => p.age >= p.life);
    for (final r in _rings) {
      r.age += dt;
    }
    _rings.removeWhere((r) => r.age >= _Ring.life);
    for (final t in _texts) {
      t.age += dt;
    }
    _texts.removeWhere((t) => t.age >= _FloatingText.life);
    notifyListeners();
  }
}

/// Paints an [EffectsController]; runs its own ticker only while busy.
class EffectsLayer extends StatefulWidget {
  const EffectsLayer({super.key, required this.controller});

  final EffectsController controller;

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
    for (final r in c._rings) {
      final t = r.age / _Ring.life;
      final radius =
          r.radius * (0.15 + 0.85 * Curves.easeOutCubic.transform(t));
      final light = r.color.withValues(alpha: r.color.a * (1 - t));
      final none = r.color.withValues(alpha: 0);
      canvas.drawCircle(
        r.center,
        radius,
        Paint()
          ..shader = RadialGradient(
            colors: [none, none, light, none],
            stops: const [0, 0.72, 0.9, 1],
          ).createShader(Rect.fromCircle(center: r.center, radius: radius)),
      );
    }
    final paint = Paint();
    for (final p in c._particles) {
      final t = p.age / p.life;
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
    for (final t in c._texts) {
      final k = t.age / _FloatingText.life;
      final rise = Curves.easeOut.transform(k) * 46;
      final alpha = k < 0.7 ? 1.0 : (1 - (k - 0.7) / 0.3);
      final pop = k < 0.15 ? 0.7 + k / 0.15 * 0.3 : 1.0;
      paintSticker(
        canvas,
        t.pos.translate(0, -rise),
        t.text,
        t.fontSize * pop,
        t.color.withValues(alpha: alpha.clamp(0, 1)),
      );
    }
  }

  @override
  bool shouldRepaint(_EffectsPainter old) => true;
}

/// Lettering that reads well on any block: [color] on a soft white rim.
void paintSticker(
  Canvas canvas,
  Offset center,
  String text,
  double fontSize,
  Color color,
) {
  for (final rim in const [true, false]) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: stickerStyle(fontSize, color, rim)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp
      ..paint(canvas, center - Offset(tp.width / 2, tp.height / 2))
      ..dispose();
  }
}

TextStyle stickerStyle(double fontSize, Color color, bool rim) => TextStyle(
  fontFamily: GameFont.family,
  fontSize: fontSize,
  height: 1.15,
  fontWeight: FontWeight.w700,
  color: rim ? null : color,
  foreground: rim
      ? (Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = fontSize * 0.24
          ..color = Colors.white.withValues(alpha: color.a))
      : null,
);

/// Big praise word ("Great!", "Perfect Clear!") that swells in and fades out.
/// A [strong] one comes down like a stamp, on the second hit of the sound.
/// Give it a new [Key] for each event to replay the animation.
class PraiseBanner extends StatefulWidget {
  const PraiseBanner({
    super.key,
    required this.text,
    this.sub,
    required this.color,
    required this.fontSize,
    this.strong = false,
  });

  final String text;
  final String? sub;
  final Color color;
  final double fontSize;
  final bool strong;

  @override
  State<PraiseBanner> createState() => _PraiseBannerState();
}

class _PraiseBannerState extends State<PraiseBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1150),
  )..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          final from = widget.strong ? 1.5 : 0.7;
          final arrive = Curves.easeOutBack.transform(
            (t / (widget.strong ? 0.2 : 0.28)).clamp(0.0, 1.0),
          );
          final scale = from + (1 - from) * arrive;
          final opacity = min(
            t / (widget.strong ? 0.04 : 0.1),
            t < 0.72 ? 1.0 : 1 - (t - 0.72) / 0.28,
          );
          final color = widget.color.withValues(alpha: opacity.clamp(0, 1));
          return Transform.translate(
            offset: Offset(0, -widget.fontSize * 0.25 * t),
            child: Transform.scale(
              scale: scale,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _word(widget.text, widget.fontSize, color),
                  if (widget.sub case final sub?)
                    _word(sub, widget.fontSize * 0.56, color),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _word(String text, double size, Color color) => Stack(
    children: [
      for (final rim in const [true, false])
        Text(text, style: stickerStyle(size, color, rim)),
    ],
  );
}
