import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../audio/sound_service.dart';
import '../l10n/l10n.dart';
import '../services/progression.dart';
import 'art.dart';
import 'game_theme.dart';
import 'widgets.dart';

/// Daily prize wheel: one free spin a day, plus one extra spin for watching
/// an ad. Prizes and odds are in [Progression.spinPrizes] / [spinWeights].
Future<void> showDailySpin(BuildContext context) =>
    showSoftDialog<void>(context, name: 'spin', (_) => const _SpinDialog());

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

  /// Pointer flick at each segment, and the coin shower after a win.
  late final AnimationController _flick = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 140),
    value: 1,
  );
  late final AnimationController _shower = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    value: 1,
  );

  final _random = Random();
  double _from = 0, _to = 0;
  int? _segment; // the one that was won
  bool _spinning = false;
  bool _adPlaying = false; // ignores a second tap while the ad plays
  int _lastTick = 0;

  static final _segments = Progression.spinPrizes.length;

  @override
  void initState() {
    super.initState();
    _c.addListener(_onTick);
  }

  @override
  void dispose() {
    _c.dispose();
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
        earned = await app.offers.watchAd('spin');
      } finally {
        _adPlaying = false;
      }
      if (!earned) return;
    }
    // Won and saved now; the wheel only shows it.
    final segment = Progression.spinSegment(_random);
    final coins = Progression.spinPrizes[segment];
    await app.profile.useSpin(extra: extra, prize: coins);
    app.stats.spin(extra: extra);
    if (!mounted) return app.profile.announceSpin();
    setState(() {
      _spinning = true;
      _segment = null;
      _from = _angle % (2 * pi);
      _to = spinTargetAngle(segment, _segments);
    });
    await _c.forward(from: 0).orCancel.catchError((_) {});
    app.profile.announceSpin();
    if (!mounted) return;
    app.sound.play(coins >= 100 ? Sfx.levelup : Sfx.coin);
    app.mediumHaptic();
    setState(() {
      _spinning = false;
      _segment = segment;
    });
    _shower.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = app.theme;
    final p = app.profile;
    final s = uiScale(context);
    final screen = MediaQuery.sizeOf(context);
    // Fit the wheel to both width and height so it fits short phones.
    final wheel = min(min(286 * s, screen.width - 96), screen.height * 0.42);
    final won = _segment == null ? null : Progression.spinPrizes[_segment!];

    Text note(String text, double size) => Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(fontSize: size * s, height: 1.25, color: theme.textSoft),
    );

    // The ad may arrive while the wheel is open.
    final action = ListenableBuilder(
      listenable: app.offers.ads.changes,
      builder: (context, _) {
        if (_spinning) {
          return SoftButton(
            label: context.l10n.spinning,
            large: true,
            onPressed: null,
          );
        }
        if (p.freeSpinAvailable) {
          return SoftButton(
            label: context.l10n.spin,
            large: true,
            onPressed: () => _spin(extra: false),
          );
        }
        if (p.extraSpinAvailable && app.offers.ads.isReady) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // AdMob policy: a random reward must say so before the ad plays,
              // so this line always comes with the button.
              note(context.l10n.extraSpinOffer, 14),
              SizedBox(height: 12 * s),
              SoftButton(
                label: context.l10n.watchAdSpin,
                kind: ButtonKind.reward,
                large: true,
                onPressed: () => _spin(extra: true),
              ),
            ],
          );
        }
        return SoftButton(
          label: context.l10n.comeBackTomorrow,
          kind: ButtonKind.secondary,
          large: true,
          onPressed: () => Navigator.pop(context),
        );
      },
    );

    return PopScope(
      // Tapping beside the wheel must not cut the moment short.
      canPop: !_spinning,
      child: DialogFrame(
        title: context.l10n.dailySpin,
        children: [
          SizedBox(
            height: 34 * s,
            child: Center(
              child: won != null
                  ? TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0.6, end: 1),
                      duration: const Duration(milliseconds: 420),
                      curve: Curves.easeOutBack,
                      builder: (_, v, child) =>
                          Transform.scale(scale: v, child: child),
                      child: FittedBox(
                        child: Text(
                          context.l10n.youWonCoins(won),
                          style: TextStyle(
                            fontSize: 24 * s,
                            fontWeight: FontWeight.w700,
                            color: readableOn(theme.accent, theme.card),
                          ),
                        ),
                      ),
                    )
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 290 * s,
                        child: note(context.l10n.freeDailySpin, 15),
                      ),
                    ),
            ),
          ),
          SizedBox(height: 16 * s),
          _wheel(wheel, theme),
          SizedBox(height: 22 * s),
          SizedBox(
            width: double.infinity,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.bottomCenter,
              child: action,
            ),
          ),
          SizedBox(height: 4 * s),
          Opacity(
            opacity: _spinning ? 0.35 : 1,
            child: QuietButton(
              label: context.l10n.close,
              onPressed: _spinning ? null : () => Navigator.pop(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _wheel(double size, GameTheme theme) {
    final rim = size * 0.045;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _RimPainter(theme)),
            ),
          ),
          AnimatedBuilder(
            animation: _c,
            builder: (_, child) =>
                Transform.rotate(angle: _angle, child: child),
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.square(size - rim * 2),
                painter: _WheelPainter(theme, _segment),
              ),
            ),
          ),
          CustomPaint(
            size: Size.square(size * 0.2),
            painter: _HubPainter(theme),
            child: SizedBox.square(
              dimension: size * 0.2,
              child: Center(
                child: GameIconView(GameIcon.star, size: size * 0.13),
              ),
            ),
          ),
          Positioned(
            top: -size * 0.05,
            child: AnimatedBuilder(
              animation: _flick,
              builder: (_, child) => Transform.rotate(
                alignment: const Alignment(0, -0.6),
                angle: -0.28 * sin(pi * _flick.value),
                child: child,
              ),
              child: CustomPaint(
                size: Size(size * 0.11, size * 0.145),
                painter: _PointerPainter(theme),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(painter: _ShowerPainter(_shower, theme)),
            ),
          ),
        ],
      ),
    );
  }
}

/// The wheel stands on a deeper base, like every button.
class _RimPainter extends CustomPainter {
  const _RimPainter(this.theme);
  final GameTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas
      ..drawCircle(
        c + Offset(0, r * 0.1),
        r * 0.98,
        Paint()
          ..color = theme.shade.withValues(alpha: theme.dark ? 0.5 : 0.18)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
      )
      ..drawCircle(
        c + Offset(0, r * 0.045),
        r,
        Paint()..color = tone(theme.action, -0.12, 1.05),
      )
      ..drawCircle(c, r, Paint()..color = theme.action);
  }

  @override
  bool shouldRepaint(_RimPainter old) => old.theme != theme;
}

class _HubPainter extends CustomPainter {
  const _HubPainter(this.theme);
  final GameTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    canvas
      ..drawCircle(c + Offset(0, r * 0.13), r, Paint()..color = theme.cardEdge)
      ..drawCircle(c, r, Paint()..color = theme.card);
  }

  @override
  bool shouldRepaint(_HubPainter old) => old.theme != theme;
}

class _WheelPainter extends CustomPainter {
  _WheelPainter(this.theme, this.won) : super(repaint: Art.loaded);

  final GameTheme theme;

  /// The segment that was just won: the others step back.
  final int? won;

  /// Neighbours always differ; the last one, the big prize, is golden.
  static const _colors = [0, 3, 1, 4, 2, 6, 3, 5];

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
      final color = theme.blocks[_colors[i % _colors.length]];
      final jackpot = Progression.spinPrizes[i] == top;
      final faded = won != null && won != i;
      canvas
        ..drawArc(
          box,
          start,
          seg,
          true,
          Paint()
            ..shader = RadialGradient(
              colors: [tone(color, 0.06, 0.85), color],
              stops: const [0.3, 1],
            ).createShader(box),
        )
        ..save()
        ..translate(c.dx, c.dy)
        ..rotate((i + 0.5) * seg);
      // Upright at the top: number near the rim, coin below it.
      final label = TextPainter(
        text: TextSpan(
          text: '${Progression.spinPrizes[i]}',
          style: TextStyle(
            fontFamily: GameFont.family,
            fontSize: r * (jackpot ? 0.21 : 0.185),
            height: 1.1,
            fontWeight: FontWeight.w700,
            color: tone(color, -0.42, 0.9),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label
        ..paint(canvas, Offset(-label.width / 2, -r * 0.92))
        ..dispose();
      final k = r * (jackpot ? 0.3 : 0.22);
      Art.paint(
        canvas,
        Rect.fromCenter(center: Offset(0, -r * 0.55), width: k, height: k),
        jackpot ? GameIcon.gift : GameIcon.coin,
      );
      canvas.restore();
      if (faded) {
        canvas.drawArc(
          box,
          start,
          seg,
          true,
          Paint()..color = theme.card.withValues(alpha: 0.62),
        );
      }
    }
    // Seams, as between the blocks.
    final seam = Paint()
      ..color = Colors.white.withValues(alpha: 0.85)
      ..strokeWidth = r * 0.018;
    for (var i = 0; i < n; i++) {
      final a = -pi / 2 + i * seg;
      canvas.drawLine(c, c + Offset(cos(a), sin(a)) * r, seam);
    }
  }

  @override
  bool shouldRepaint(_WheelPainter old) => old.won != won || old.theme != theme;
}

class _PointerPainter extends CustomPainter {
  const _PointerPainter(this.theme);
  final GameTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final drop = Path()
      ..moveTo(w / 2, h)
      ..cubicTo(w * 0.38, h * 0.72, 0, h * 0.58, 0, h * 0.34)
      ..arcToPoint(Offset(w, h * 0.34), radius: Radius.circular(w / 2))
      ..cubicTo(w, h * 0.58, w * 0.62, h * 0.72, w / 2, h)
      ..close();
    canvas
      ..drawPath(
        drop.shift(Offset(0, h * 0.07)),
        Paint()
          ..color = theme.shade.withValues(alpha: 0.35)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.05),
      )
      ..drawPath(drop, Paint()..color = Colors.white)
      ..drawCircle(
        Offset(w / 2, h * 0.34),
        w * 0.24,
        Paint()..color = theme.action,
      );
  }

  @override
  bool shouldRepaint(_PointerPainter old) => old.theme != theme;
}

/// Coins and little blocks fly out of the wheel after a win.
class _ShowerPainter extends CustomPainter {
  _ShowerPainter(this.time, this.theme) : super(repaint: time);
  final Animation<double> time;
  final GameTheme theme;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    if (t >= 1 || t <= 0) return;
    final c = size.center(Offset.zero);
    final r = Random(3);
    for (var i = 0; i < 22; i++) {
      final a = -pi / 2 + (r.nextDouble() - 0.5) * 3.6;
      final v = size.width * (0.7 + r.nextDouble() * 0.8);
      final at =
          c + Offset(cos(a) * v * t, sin(a) * v * t + size.width * 1.4 * t * t);
      final k = size.width * (0.06 + r.nextDouble() * 0.045);
      final grow = min(1.0, t * 8) * (t > 0.8 ? (1 - t) * 5 : 1);
      final spin = (r.nextDouble() - 0.5) * 7;
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(spin * t);
      if (i.isEven) {
        // Coins flip as they fly.
        canvas.scale(grow * (0.35 + 0.65 * cos(t * 8 + i).abs()), grow);
        Art.paint(
          canvas,
          Rect.fromCenter(center: Offset.zero, width: k * 1.3, height: k * 1.3),
          GameIcon.coin,
        );
      } else {
        canvas
          ..scale(grow)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(
                center: Offset.zero,
                width: k * 0.7,
                height: k * 0.7,
              ),
              Radius.circular(k * 0.16),
            ),
            Paint()..color = theme.blocks[i % theme.blocks.length],
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ShowerPainter old) => old.theme != theme;
}
