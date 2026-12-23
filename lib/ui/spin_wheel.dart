import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../audio/sound_service.dart';
import '../l10n/l10n.dart';
import '../services/progression.dart';
import 'block_face.dart';
import 'game_icons.dart';
import 'game_theme.dart';
import 'scenery.dart';
import 'widgets.dart';

/// Daily prize wheel: one free spin a day, plus one extra spin for watching
/// an ad. Prizes and odds are in [Progression.spinPrizes] / [spinWeights].
Future<void> showDailySpin(BuildContext context) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: true,
  barrierLabel: context.l10n.close,
  barrierColor: const Color(0xFF1C0F33).withValues(alpha: 0.86),
  transitionDuration: const Duration(milliseconds: 320),
  pageBuilder: (_, _, _) => const _SpinDialog(),
  transitionBuilder: (context, anim, _, child) => FadeTransition(
    opacity: anim,
    child: ScaleTransition(
      scale: Tween(
        begin: 0.7,
        end: 1.0,
      ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
      child: child,
    ),
  ),
);

/// Wheel angle (radians, clockwise) that puts the middle of [segment] under
/// the pointer at the top, after [turns] full rotations.
double spinTargetAngle(int segment, int segments, {int turns = 5}) {
  final seg = 2 * pi / segments;
  return turns * 2 * pi - (segment + 0.5) * seg;
}

class _SpinDialog extends StatefulWidget {
  const _SpinDialog();

  @override
  State<_SpinDialog> createState() => _SpinDialogState();
}

class _SpinDialogState extends State<_SpinDialog>
    with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3800),
  );

  /// Turning light rays and running bulbs.
  late final AnimationController _lights = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );

  /// Pointer flick at each segment, and the coin shower after a win.
  late final AnimationController _flick = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    value: 1,
  );
  late final AnimationController _shower = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    value: 1,
  );

  final _random = Random();
  double _from = 0, _to = 0;
  int? _prize;
  bool _spinning = false;
  bool _adPlaying = false; // ignores a second tap while the ad plays
  int _lastTick = 0;

  static const _segments = 8;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onTick);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect the phone's "reduce motion" setting.
    if (MediaQuery.disableAnimationsOf(context)) {
      _lights.stop();
    } else if (!_lights.isAnimating) {
      _lights.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _lights.dispose();
    _flick.dispose();
    _shower.dispose();
    super.dispose();
  }

  double get _angle =>
      _from + (_to - _from) * Curves.easeOutCubic.transform(_c.value);

  void _onTick() {
    // A soft tick each time a segment passes the pointer.
    final tick = (_angle / (2 * pi / _segments)).floor();
    if (tick != _lastTick) {
      _lastTick = tick;
      AppScope.read(context).sound.play(Sfx.pickup);
      _flick.forward(from: 0);
    }
  }

  Future<void> _spin({required bool extra}) async {
    final app = AppScope.read(context);
    if (_spinning || _adPlaying) return;
    if (extra) {
      _adPlaying = true;
      final bool earned;
      try {
        earned = await app.offers.watchAd();
      } finally {
        _adPlaying = false;
      }
      if (!earned || !mounted) return;
    }
    final segment = Progression.spinSegment(_random);
    await app.profile.useSpin(extra: extra);
    if (!mounted) return;
    setState(() {
      _spinning = true;
      _prize = null;
      _from = _angle % (2 * pi);
      _to = spinTargetAngle(segment, _segments);
    });
    await _c.forward(from: 0);
    if (!mounted) return;
    final coins = Progression.spinPrizes[segment];
    await app.profile.addCoins(coins);
    app.sound.play(coins >= 100 ? Sfx.levelup : Sfx.coin);
    app.mediumHaptic();
    if (!mounted) return;
    setState(() {
      _spinning = false;
      _prize = coins;
    });
    _shower.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.profile;
    final s = uiScale(context);
    final screen = MediaQuery.sizeOf(context);
    // Fit the wheel to both width and height so it fits short phones.
    final wheel = min(min(350 * s, screen.width - 44), screen.height * 0.5);
    const gold = ActionColor.reward;

    final Widget action;
    if (_spinning) {
      action = SoftButton(
        label: context.l10n.spinning,
        color: gold,
        large: true,
        minWidth: 230,
        onPressed: null,
      );
    } else if (p.freeSpinAvailable) {
      action = SoftButton(
        label: context.l10n.spin,
        icon: Icons.refresh_rounded,
        color: ActionColor.play,
        large: true,
        minWidth: 230,
        onPressed: () => _spin(extra: false),
      );
    } else if (p.extraSpinAvailable && app.offers.ads.isReady) {
      // AdMob policy: random rewards must say so before the ad plays.
      action = Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            context.l10n.extraSpinOffer,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14 * s,
              fontWeight: FontWeight.w500,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 8 * s),
          SoftButton(
            label: context.l10n.watchAdSpin,
            icon: Icons.play_circle_rounded,
            color: gold,
            minWidth: 230,
            onPressed: () => _spin(extra: true),
          ),
        ],
      );
    } else {
      action = SoftButton(
        label: context.l10n.comeBackTomorrow,
        color: gold,
        minWidth: 230,
        onPressed: () => Navigator.pop(context),
      );
    }

    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _lights,
                builder: (_, child) => Transform.rotate(
                  angle: _lights.value * 2 * pi / 7,
                  child: child,
                ),
                child: const RepaintBoundary(
                  child: CustomPaint(painter: _RaysPainter()),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 8),
              child: Material(
                color: Colors.transparent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: 330 * s),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          context.l10n.dailySpin,
                          style: TextStyle(
                            fontSize: 34 * s,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(height: 4 * s),
                    SizedBox(
                      height: 42 * s,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: _prize != null
                            ? TweenAnimationBuilder<double>(
                                key: ValueKey(_shower),
                                tween: Tween(begin: 0.4, end: 1),
                                duration: const Duration(milliseconds: 600),
                                curve: Curves.elasticOut,
                                builder: (_, v, child) =>
                                    Transform.scale(scale: v, child: child),
                                child: Text(
                                  context.l10n.youWonCoins(_prize!),
                                  style: TextStyle(
                                    fontSize: 28 * s,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFFFFD84D),
                                  ),
                                ),
                              )
                            : Text(
                                context.l10n.freeDailySpin,
                                style: TextStyle(
                                  fontSize: 17 * s,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                    SizedBox(height: 14 * s),
                    _wheel(wheel, app.theme),
                    SizedBox(height: 18 * s),
                    action,
                    SizedBox(
                      height: 46 * s,
                      child: _spinning
                          ? null
                          : TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: Text(
                                context.l10n.close,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16 * s,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _wheel(double size, GameTheme theme) {
    final rim = size * 0.075;
    final hub = size * 0.19;
    final won = _prize == null ? null : Progression.spinPrizes.indexOf(_prize!);
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          const Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _RimPainter())),
          ),
          AnimatedBuilder(
            animation: _c,
            builder: (_, child) =>
                Transform.rotate(angle: _angle, child: child),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.square(size - rim * 2),
                painter: _WheelPainter(won),
              ),
            ),
          ),
          // Fixed light on the turning wheel, and the running bulbs.
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _BulbPainter(_lights, fast: _spinning || won != null),
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFFF1CC),
              border: Border.all(
                color: const Color(0xFFF0A000),
                width: size * 0.014,
              ),
              boxShadow: const [
                BoxShadow(color: Color(0x66000000), blurRadius: 10),
              ],
            ),
            child: Padding(
              padding: EdgeInsets.all(hub * 0.24),
              child: BlockView.hero(
                size: hub * 0.82,
                mood: won != null ? FaceMood.joy : FaceMood.awake,
              ),
            ),
          ),
          Positioned(
            top: -size * 0.055,
            child: AnimatedBuilder(
              animation: _flick,
              builder: (_, child) => Transform.rotate(
                alignment: const Alignment(0, -0.6),
                angle: -0.32 * sin(pi * _flick.value),
                child: child,
              ),
              child: CustomPaint(
                size: Size(size * 0.13, size * 0.17),
                painter: const _PointerPainter(),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _ShowerPainter(_shower)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Light rays fanning out behind the wheel.
class _RaysPainter extends CustomPainter {
  const _RaysPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.longestSide * 0.75;
    final path = Path();
    for (var i = 0; i < 14; i++) {
      final a = i / 14 * 2 * pi, b = (i + 0.5) / 14 * 2 * pi;
      path
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + cos(a) * r, c.dy + sin(a) * r)
        ..lineTo(c.dx + cos(b) * r, c.dy + sin(b) * r)
        ..close();
    }
    canvas.drawPath(
      path,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x99C77DFF), Color(0x55A855F7), Color(0x00A855F7)],
          stops: [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_RaysPainter old) => false;
}

class _RimPainter extends CustomPainter {
  const _RimPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas
      ..drawCircle(
        c + Offset(0, r * 0.06),
        r,
        Paint()..color = const Color(0xFF7A2E00),
      )
      ..drawCircle(c, r, Paint()..color = const Color(0xFFB85A00))
      ..drawCircle(
        c,
        r * 0.98,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFFFF0A0), Color(0xFFFFC21F), Color(0xFFF08A00)],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      )
      ..drawCircle(c, r * 0.87, Paint()..color = const Color(0xFF9A3D00));
  }

  @override
  bool shouldRepaint(_RimPainter old) => false;
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.won);

  /// The segment that was just won: the others step back.
  final int? won;

  static const _colors = [
    Color(0xFF3FA9F5),
    Color(0xFFFF5F9E),
    Color(0xFF43C463),
    Color(0xFF9259F0),
    Color(0xFFFF7A2F),
    Color(0xFF1FB9C4),
    Color(0xFFE5488C),
    Color(0xFFFFC21F), // the jackpot
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final n = Progression.spinPrizes.length;
    final seg = 2 * pi / n;
    final box = Rect.fromCircle(center: c, radius: r);
    final top = Progression.spinPrizes.reduce(max);
    for (var i = 0; i < n; i++) {
      // Segment i is centred at angle (i + 0.5) * seg clockwise from the top.
      final start = -pi / 2 + i * seg;
      final color = _colors[i % _colors.length];
      final jackpot = Progression.spinPrizes[i] == top;
      canvas
        ..drawArc(
          box,
          start,
          seg,
          true,
          Paint()
            ..shader = RadialGradient(
              colors: [
                Color.lerp(color, Colors.white, 0.45)!,
                color,
                shiftColor(color, -0.1),
              ],
              stops: const [0.1, 0.7, 1],
            ).createShader(box),
        )
        ..drawLine(
          c,
          c + Offset(cos(start), sin(start)) * r,
          Paint()
            ..color = const Color(0xFFFFE9A8)
            ..strokeWidth = r * 0.022,
        )
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate((i + 0.5) * seg);
      // Upright at the top: number near the rim, coin below it.
      final label = TextPainter(
        text: TextSpan(
          text: '${Progression.spinPrizes[i]}',
          style: gameText(
            r * (jackpot ? 0.19 : 0.17),
            ink: shiftColor(color, -0.34),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label
        ..paint(canvas, Offset(-label.width / 2, -r * 0.93))
        ..dispose();
      final k = r * (jackpot ? 0.27 : 0.2);
      paintGameIcon(
        canvas,
        Rect.fromCenter(center: Offset(0, -r * 0.58), width: k, height: k),
        jackpot ? GameIcon.gift : GameIcon.coin,
      );
      canvas.restore();
      if (won != null && won != i) {
        canvas.drawArc(
          box,
          start,
          seg,
          true,
          Paint()..color = const Color(0x8C2B0F45),
        );
      }
    }
    // Shade from the rim, so the wheel sits inside it.
    canvas.drawCircle(
      c,
      r * 0.975,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.05
        ..color = const Color(0x33000000),
    );
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.won != won;
}

/// Bulbs around the rim that light up in turn.
class _BulbPainter extends CustomPainter {
  _BulbPainter(this.time, {required this.fast}) : super(repaint: time);
  final Animation<double> time;
  final bool fast;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    const n = 24;
    final step = (time.value * (fast ? 128 : 32)).floor();
    for (var i = 0; i < n; i++) {
      final a = (i + 0.5) / n * 2 * pi;
      final at = c + Offset(cos(a), sin(a)) * r * 0.925;
      final on = (i + step) % 3 == 0;
      if (on) {
        canvas.drawCircle(
          at,
          r * 0.05,
          Paint()..color = const Color(0x66FFFFFF),
        );
      }
      canvas.drawCircle(
        at,
        r * 0.028,
        Paint()..color = on ? Colors.white : const Color(0xFFD9480F),
      );
    }
  }

  @override
  bool shouldRepaint(_BulbPainter old) => old.fast != fast;
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    Path drop(double inset) => Path()
      ..moveTo(w / 2, h - inset * 1.6)
      ..cubicTo(w * 0.4, h * 0.72, inset, h * 0.55, inset, h * 0.32)
      ..arcToPoint(
        Offset(w - inset, h * 0.32),
        radius: Radius.circular(w / 2 - inset),
      )
      ..cubicTo(w - inset, h * 0.55, w * 0.6, h * 0.72, w / 2, h - inset * 1.6)
      ..close();
    canvas
      ..drawPath(
        drop(0).shift(Offset(0, h * 0.05)),
        Paint()..color = const Color(0x55000000),
      )
      ..drawPath(drop(0), Paint()..color = const Color(0xFF8E1230))
      ..drawPath(drop(w * 0.05), Paint()..color = Colors.white)
      ..drawPath(
        drop(w * 0.13),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF7A8A), Color(0xFFE0213F)],
          ).createShader(Offset.zero & size),
      )
      ..drawCircle(
        Offset(w / 2, h * 0.33),
        w * 0.15,
        Paint()..color = const Color(0xFFFFD84D),
      );
  }

  @override
  bool shouldRepaint(_PointerPainter old) => false;
}

/// Coins and stars fly out of the wheel after a win.
class _ShowerPainter extends CustomPainter {
  _ShowerPainter(this.time) : super(repaint: time);
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    if (t >= 1 || t <= 0) return;
    final c = size.center(Offset.zero);
    final r = Random(3);
    for (var i = 0; i < 26; i++) {
      final a = -pi / 2 + (r.nextDouble() - 0.5) * 3.6;
      final v = size.width * (0.7 + r.nextDouble() * 0.9);
      final at =
          c + Offset(cos(a) * v * t, sin(a) * v * t + size.width * 1.5 * t * t);
      final k = size.width * (0.055 + r.nextDouble() * 0.045);
      final grow = min(1.0, t * 8) * (t > 0.8 ? (1 - t) * 5 : 1);
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate((r.nextDouble() - 0.5) * 9 * t)
        // Coins flip as they fly.
        ..scale(grow * (0.35 + 0.65 * cos(t * 9 + i).abs()), grow);
      final box = Rect.fromCenter(center: Offset.zero, width: k, height: k);
      i.isEven
          ? paintGameIcon(canvas, box, GameIcon.coin)
          : paintStar(
              canvas,
              Offset.zero,
              k * 0.5,
              Paint()
                ..color = const [
                  Color(0xFFFFE07A),
                  Color(0xFFFF8DB8),
                  Color(0xFF8DF0FF),
                ][i % 3],
            );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ShowerPainter old) => false;
}
