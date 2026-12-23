import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../game/level.dart';
import '../l10n/l10n.dart';
import 'board_painter.dart';
import 'cub_art.dart';
import 'game_icons.dart';
import 'game_screen.dart';
import 'scenery.dart';
import 'widgets.dart';

/// The Journey map: a winding road that starts at the bottom with level 1 and
/// climbs through a new land every ten levels. A cub waits on the next level.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

class _JourneyScreenState extends State<JourneyScreen>
    with SingleTickerProviderStateMixin {
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);
  ScrollController? _scroll;

  static const _rowHeight = 112.0;

  double get _row => _rowHeight * uiScale(context);

  /// Ground below level 1 (behind the play button) and sky above the last.
  double get _foot =>
      118 * uiScale(context) + MediaQuery.paddingOf(context).bottom;
  double get _head =>
      190 * uiScale(context) + MediaQuery.paddingOf(context).top;

  /// Scroll offset with [level] a little below the middle of the screen.
  double _offsetOf(int level) => max(
    0,
    _foot + (level - 0.5) * _row - MediaQuery.sizeOf(context).height * 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll ??= ScrollController(
      initialScrollOffset: _offsetOf(
        AppScope.read(context).profile.journeyLevel,
      ),
    );
  }

  @override
  void dispose() {
    _pulse.dispose();
    _scroll?.dispose();
    super.dispose();
  }

  Future<void> _open(int number) async {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (_, _, _) => GameScreen(level: LevelSpec.generate(number)),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
    if (!mounted || !_scroll!.hasClients) return;
    // Travel up the road to the level that is next now.
    final to = _offsetOf(AppScope.read(context).profile.journeyLevel);
    await _scroll!.animateTo(
      min(to, _scroll!.position.maxScrollExtent),
      duration: const Duration(milliseconds: 700),
      curve: Curves.easeInOutCubic,
    );
  }

  /// A look at the level before playing it.
  Future<void> _preview(int number) async {
    final play = await showLevelIntro(context, number);
    if (play && mounted) await _open(number);
  }

  @override
  Widget build(BuildContext context) {
    final p = AppScope.of(context).profile;
    final s = uiScale(context);
    final l = context.l10n;
    final current = p.journeyLevel;
    final stars = p.journeyStars;
    final levels = current + 12;
    final row = _row;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView.builder(
              controller: _scroll,
              reverse: true,
              padding: EdgeInsets.zero,
              itemCount: levels + 2,
              itemExtentBuilder: (i, _) => i > levels + 1
                  ? null
                  : i == 0
                  ? _foot
                  : i == levels + 1
                  ? _head
                  : row,
              itemBuilder: (context, i) {
                if (i == 0 || i == levels + 1) {
                  return CustomPaint(
                    painter: _LandPainter(
                      level: i,
                      reached: current,
                      scale: s,
                      end: i != 0,
                    ),
                  );
                }
                return _LevelTile(
                  number: i,
                  current: current,
                  stars: stars[i] ?? 0,
                  pulse: _pulse,
                  onTap: i <= current ? () => _preview(i) : null,
                );
              },
            ),
          ),
          // Top bar over the map.
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: SafeArea(
              bottom: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 520 * s),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(12 * s, 8 * s, 12 * s, 0),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            RoundIconButton(
                              icon: Icons.arrow_back_rounded,
                              tooltip: l.back,
                              onPressed: () => Navigator.of(context).pop(),
                            ),
                            Expanded(
                              child: Center(child: RibbonTitle(l.journey)),
                            ),
                            const CoinChip(),
                          ],
                        ),
                        if (p.journeyWinStreak > 0)
                          Padding(
                            padding: EdgeInsets.only(top: 6 * s),
                            child: _StreakPill(
                              l.journeyStreak(
                                p.journeyWinStreak,
                                25 * min(p.journeyWinStreak, 4),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(24 * s, 0, 24 * s, 16 * s),
                  child: SizedBox(
                    width: 340 * s,
                    child: SoftButton(
                      label: l.playLevel(current),
                      icon: Icons.play_arrow_rounded,
                      color: const Color(0xFF2FA84F),
                      large: true,
                      onPressed: () => _open(current),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StreakPill extends StatelessWidget {
  const _StreakPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 6 * s),
      decoration: BoxDecoration(
        color: theme.hud,
        borderRadius: BorderRadius.circular(18 * s),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14 * s,
          fontWeight: FontWeight.w500,
          color: Colors.white,
        ),
      ),
    );
  }
}

/// Pop-up with the goal of a level. True when the player wants to play it.
Future<bool> showLevelIntro(BuildContext context, int number) async {
  final level = LevelSpec.generate(number);
  final play = await showGeneralDialog<bool>(
    context: context,
    barrierDismissible: true,
    barrierLabel: context.l10n.close,
    barrierColor: const Color(0xFF1C0F33).withValues(alpha: 0.6),
    transitionDuration: const Duration(milliseconds: 240),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween(
          begin: 0.85,
          end: 1.0,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
    pageBuilder: (context, _, _) {
      final app = AppScope.of(context);
      final theme = app.theme;
      final s = uiScale(context);
      final l = context.l10n;
      final stars = app.profile.journeyStars[number] ?? 0;
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: 360 * s),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Material(
              color: Colors.transparent,
              child: RibbonPanel(
                title: l.levelLabel(number),
                scrollable: true,
                hero: PeekingCub(color: CubArt.hero, mood: CubMood.awake),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 3; i++)
                          GameIconView(
                            i < stars ? GameIcon.star : GameIcon.starEmpty,
                            size: (i == 1 ? 60 : 48) * s,
                          ),
                      ],
                    ),
                    SizedBox(height: 12 * s),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        level.goal == LevelGoal.gems
                            ? CustomPaint(
                                size: Size.square(40 * s),
                                painter: _GemBadge(),
                              )
                            : GameIconView(GameIcon.target, size: 34 * s),
                        SizedBox(width: 8 * s),
                        Flexible(
                          child: Text(
                            level.goalTextIn(l),
                            style: TextStyle(
                              fontSize: 19 * s,
                              fontWeight: FontWeight.w700,
                              color: theme.text,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 18 * s),
                    SoftButton(
                      label: l.playLevel(number),
                      icon: Icons.play_arrow_rounded,
                      color: const Color(0xFF2FA84F),
                      large: true,
                      onPressed: () => Navigator.pop(context, true),
                    ),
                    TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: Text(
                        l.close,
                        style: TextStyle(
                          color: theme.textSoft,
                          fontSize: 15 * s,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  return play ?? false;
}

// ------------------------------------------------------------------- the map

/// Where the road is at [t] levels up, as -1..1 of the road's half width.
double _roadX(double t) => sin((t - 1) * 0.9) * 0.72;

/// Half the width the road may use on a screen [width] wide.
double _roadHalf(double width, double s) => min(width / 2 - 48 * s, 190 * s);

enum _LandKind { meadow, beach, mushrooms, desert, snow, stars }

class _Land {
  const _Land(this.kind, this.ground, this.patch, this.sign);
  final _LandKind kind;
  final Color ground;
  final Color patch;
  final Color sign;

  static const _all = [
    _Land(
      _LandKind.meadow,
      Color(0xFF8ED968),
      Color(0xFF7CCB58),
      Color(0xFF3E8E32),
    ),
    _Land(
      _LandKind.beach,
      Color(0xFFFFE09A),
      Color(0xFFFFD27C),
      Color(0xFF1272C4),
    ),
    _Land(
      _LandKind.mushrooms,
      Color(0xFF5FBFA0),
      Color(0xFF4FAF92),
      Color(0xFFC23E86),
    ),
    _Land(
      _LandKind.desert,
      Color(0xFFFFB777),
      Color(0xFFF8A561),
      Color(0xFFD2432F),
    ),
    _Land(
      _LandKind.snow,
      Color(0xFFDDEFFF),
      Color(0xFFC9E3FB),
      Color(0xFF3B7FD0),
    ),
    _Land(
      _LandKind.stars,
      Color(0xFF7B62D9),
      Color(0xFF6C53CB),
      Color(0xFF9259F0),
    ),
  ];

  static _Land of(int level) => _all[(max(level, 1) - 1) ~/ 10 % _all.length];
}

/// One level's slice of the map: ground, road and scenery. Slices share the
/// same formulas at their edges, so the map looks like one long painting.
class _LandPainter extends CustomPainter {
  _LandPainter({
    required this.level,
    required this.reached,
    required this.scale,
    this.end = false,
  });

  final int level;

  /// The player's next level: the road is golden up to here.
  final int reached;
  final double scale;

  /// The last slice: the road disappears into the clouds.
  final bool end;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, s = scale;
    final land = _Land.of(end ? level - 1 : level);
    final r = Random(level * 911 + 5);
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..drawRect(Offset.zero & size, Paint()..color = land.ground);

    // Soft patches of a second tone.
    for (var i = 0; i < 3; i++) {
      final rw = w * (0.12 + r.nextDouble() * 0.2);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(w * r.nextDouble(), h * (0.3 + 0.4 * r.nextDouble())),
          width: rw * 2,
          height: h * 0.4,
        ),
        Paint()..color = land.patch,
      );
    }

    // A wavy shore where a new land begins.
    final first = !end && level > 1 && (level - 1) % 10 == 0;
    if (first) {
      final below = _Land.of(level - 1);
      for (final (lift, color) in [
        (13 * s, Color.lerp(land.ground, Colors.white, 0.55)!),
        (5 * s, shiftColor(below.ground, -0.1)),
        (0.0, below.ground),
      ]) {
        final path = Path()..moveTo(0, h);
        for (var x = 0.0; x <= w + 6; x += 6) {
          path.lineTo(x, h - 16 * s - lift + sin(x / (34 * s)) * 6 * s);
        }
        path.lineTo(w, h);
        canvas.drawPath(path..close(), Paint()..color = color);
      }
    }

    _road(canvas, size);
    if (level > 0 && !end) _props(canvas, size, land, r, sign: first);
    if (first) _sign(canvas, size, land);
    if (end) {
      for (var i = 0; i < 9; i++) {
        paintCloud(
          canvas,
          Offset(w * i / 8, h * (0.42 - 0.1 * (i % 2))),
          max(w * 0.13, 70 * s),
          Colors.white,
        );
      }
      canvas.drawRect(
        Rect.fromLTRB(0, 0, w, h * 0.42),
        Paint()..color = Colors.white,
      );
    }
    canvas.restore();
  }

  void _road(Canvas canvas, Size size) {
    final w = size.width, h = size.height, s = scale;
    final half = _roadHalf(w, s);
    // This slice covers levels [level - 0.5, level + 0.5]; the foot leads in.
    Path road(double from, double to) {
      final path = Path();
      for (var i = 0; i <= 24; i++) {
        final t = from + (to - from) * i / 24;
        final y = h - (t - (level - 0.5)) * _JourneyScreenState._rowHeight * s;
        final x = w / 2 + _roadX(t) * half;
        i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
      }
      return path;
    }

    Paint stroke(Color c, double width) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = width * s;

    final from = level == 0 ? -0.9 : level - 0.6;
    // The foot slice is measured from its own top edge.
    final base = level == 0
        ? (Path p) => p.shift(Offset(0, _JourneyScreenState._rowHeight * s - h))
        : (Path p) => p;
    final all = base(road(from, level + 0.6));
    canvas
      ..drawPath(
        all.shift(Offset(0, 5 * s)),
        stroke(const Color(0x2E1E0B3A), 36),
      )
      ..drawPath(all, stroke(const Color(0xFFB98A5E), 34))
      ..drawPath(all, stroke(const Color(0xFFFFF0D2), 26));
    // Walked part: golden stepping stones.
    final done = min(level + 0.6, reached.toDouble());
    if (done > from && level < reached + 1) {
      canvas.drawPath(
        base(road(from, done)),
        stroke(const Color(0xFFFFCB45), 26),
      );
    }
    for (final metric in all.computeMetrics()) {
      for (var d = 6 * s; d < metric.length; d += 19 * s) {
        final at = metric.getTangentForOffset(d)!.position;
        canvas.drawOval(
          Rect.fromCenter(center: at, width: 9 * s, height: 6 * s),
          Paint()..color = const Color(0x40A0702F),
        );
      }
    }
  }

  /// Scenery on both sides, keeping clear of the road.
  void _props(
    Canvas canvas,
    Size size,
    _Land land,
    Random r, {
    required bool sign,
  }) {
    final w = size.width, h = size.height, s = scale;
    final half = _roadHalf(w, s);
    final x0 = w / 2 + _roadX(level - 0.5) * half;
    final x1 = w / 2 + _roadX(level + 0.5) * half;
    final x2 = w / 2 + _roadX(level.toDouble()) * half;
    final left = min(min(x0, x1), x2) - 46 * s;
    final right = max(max(x0, x1), x2) + 46 * s;
    // From back to front, so nearer things overlap farther ones.
    final signX = x2 + (x2 > w / 2 ? -_signGap : _signGap) * s;
    final spots = <Offset>[];
    for (var i = 0; i < 14 && spots.length < max(4, w / (110 * s)); i++) {
      final at = Offset(
        r.nextDouble() * w,
        h * (0.68 + r.nextDouble() * (sign ? 0.1 : 0.28)),
      );
      if (sign && (at.dx - signX).abs() < 70 * s) continue;
      final sizeHere = 34 * s;
      if (at.dx > left - sizeHere * 0.4 && at.dx < right + sizeHere * 0.4) {
        continue;
      }
      if (spots.any((o) => (o.dx - at.dx).abs() < 44 * s)) continue;
      spots.add(at);
    }
    spots.sort((a, b) => a.dy.compareTo(b.dy));
    for (final at in spots) {
      final big = (52 + r.nextDouble() * 20) * s;
      final k = r.nextInt(4);
      switch (land.kind) {
        case _LandKind.meadow:
          k < 2
              ? paintTree(canvas, at, big, const Color(0xFF4DB04A))
              : k == 2
              ? paintFlower(canvas, at, 9 * s, const Color(0xFFFF7DB0))
              : paintFlower(canvas, at, 8 * s, Colors.white);
        case _LandKind.beach:
          k < 2
              ? paintPalm(canvas, at, big)
              : k == 2
              ? paintStar(
                  canvas,
                  at,
                  11 * s,
                  Paint()..color = const Color(0xFFFF7F62),
                )
              : paintRock(canvas, at, 17 * s, const Color(0xFFB9C4D0));
        case _LandKind.mushrooms:
          k < 3
              ? paintMushroom(canvas, at, (24 + r.nextDouble() * 18) * s)
              : paintTree(canvas, at, big, const Color(0xFF2F8F7A));
        case _LandKind.desert:
          k < 2
              ? paintCactus(canvas, at, big)
              : paintRock(canvas, at, 20 * s, const Color(0xFFD97B55));
        case _LandKind.snow:
          k < 3
              ? paintPine(canvas, at, big, const Color(0xFF4FA58F))
              : paintSnowman(canvas, at, big * 0.85);
        case _LandKind.stars:
          k < 2
              ? paintStar(
                  canvas,
                  at,
                  (7 + r.nextDouble() * 8) * s,
                  Paint()..color = const Color(0xFFFFE07A),
                )
              : k == 2
              ? paintPine(canvas, at, big, const Color(0xFF4B369E))
              : paintRock(canvas, at, 19 * s, const Color(0xFFA48DF0));
      }
    }
  }

  static const _signGap = 142.0;

  /// "11 - 20" on a wooden board at the start of each land.
  void _sign(Canvas canvas, Size size, _Land land) {
    final w = size.width, h = size.height, s = scale;
    final x = w / 2 + _roadX(level.toDouble()) * _roadHalf(w, s);
    final tp = TextPainter(
      text: TextSpan(
        text: '$level–${level + 9}',
        style: gameText(17 * s, ink: shiftColor(land.sign, -0.25)),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final bw = tp.width + 26 * s, bh = 32 * s;
    final cx = x > w / 2
        ? max(bw / 2 + 12 * s, x - _signGap * s)
        : min(w - bw / 2 - 12 * s, x + _signGap * s);
    final top = h * 0.2;
    canvas.drawRRect(
      RRect.fromLTRBR(
        cx - 4 * s,
        top + bh * 0.6,
        cx + 4 * s,
        top + bh + 26 * s,
        Radius.circular(3 * s),
      ),
      Paint()..color = const Color(0xFF8A5A3C),
    );
    final board = RRect.fromLTRBR(
      cx - bw / 2,
      top,
      cx + bw / 2,
      top + bh,
      Radius.circular(10 * s),
    );
    canvas
      ..drawRRect(
        board.shift(Offset(0, 4 * s)),
        Paint()..color = shiftColor(land.sign, -0.2),
      )
      ..drawRRect(board, Paint()..color = land.sign)
      ..drawRRect(
        board.deflate(3 * s),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5 * s
          ..color = Colors.white54,
      );
    tp
      ..paint(canvas, Offset(cx - tp.width / 2, top + (bh - tp.height) / 2))
      ..dispose();
  }

  @override
  bool shouldRepaint(_LandPainter old) =>
      old.level != level ||
      old.reached != reached ||
      old.scale != scale ||
      old.end != end;
}

class _LevelTile extends StatelessWidget {
  const _LevelTile({
    required this.number,
    required this.current,
    required this.stars,
    required this.pulse,
    required this.onTap,
  });

  final int number;
  final int current;
  final int stars;
  final Animation<double> pulse;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    final isNow = number == current, locked = number > current;
    final size = (isNow ? 70 : 60) * s;
    final gem = LevelSpec.generate(number).goal == LevelGoal.gems;

    Widget node = CustomPaint(
      size: Size.square(size),
      painter: _NodePainter(
        locked
            ? const Color(0xFFB9B4CC)
            : isNow
            ? const Color(0xFFFF8A1F)
            : const Color(0xFF8B5CF6),
        locked: locked,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Padding(
          padding: EdgeInsets.fromLTRB(9 * s, 7 * s, 9 * s, 14 * s),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$number',
              style: gameText(
                (isNow ? 28 : 23) * s,
                ink: locked
                    ? const Color(0xFF6F6890)
                    : isNow
                    ? const Color(0xFF9A3D00)
                    : const Color(0xFF4A1FB0),
              ),
            ),
          ),
        ),
      ),
    );
    if (isNow) {
      node = ScaleTransition(
        scale: Tween(
          begin: 0.97,
          end: 1.06,
        ).animate(CurvedAnimation(parent: pulse, curve: Curves.easeInOut)),
        child: node,
      );
    }

    return LayoutBuilder(
      builder: (context, box) {
        final x =
            box.maxWidth / 2 +
            _roadX(number.toDouble()) * _roadHalf(box.maxWidth, s);
        final y = box.maxHeight / 2 + (isNow ? 8 * s : 0);
        final cub = 50 * s;
        // The cub stands beside its level, on the side with more room.
        final cubX = x > box.maxWidth / 2 ? x - 66 * s : x + 66 * s;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _LandPainter(
                    level: number,
                    reached: current,
                    scale: s,
                  ),
                ),
              ),
            ),
            Positioned(
              left: x - size / 2,
              top: y - size / 2,
              child: Semantics(
                button: !locked,
                enabled: !locked,
                label: context.l10n.levelLabel(number),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap == null
                      ? null
                      : () {
                          app.tap();
                          onTap!();
                        },
                  child: node,
                ),
              ),
            ),
            if (gem)
              Positioned(
                left: x + size * 0.4 - 30 * s,
                top: y - size * 0.4 - 30 * s,
                child: IgnorePointer(
                  child: Opacity(
                    opacity: locked ? 0.75 : 1,
                    child: CustomPaint(
                      size: Size.square(60 * s),
                      painter: _GemBadge(),
                    ),
                  ),
                ),
              ),
            if (number < current)
              Positioned(
                left: x - 36 * s,
                top: y + size * 0.27,
                child: IgnorePointer(
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: EdgeInsets.only(top: i == 1 ? 6 * s : 0),
                          child: GameIconView(
                            i < stars ? GameIcon.star : GameIcon.starEmpty,
                            size: 24 * s,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            if (isNow)
              Positioned(
                left: cubX - cub / 2,
                top: y - cub * 0.55,
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: pulse,
                    builder: (context, child) => Transform.translate(
                      offset: Offset(
                        0,
                        -5 * s * Curves.easeOut.transform(pulse.value),
                      ),
                      child: child,
                    ),
                    child: CubView(size: cub, color: CubArt.hero),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A thick glossy button seen slightly from above.
class _NodePainter extends CustomPainter {
  _NodePainter(this.color, {required this.locked});
  final Color color;
  final bool locked;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final face = Rect.fromLTWH(w * 0.03, 0, w * 0.94, h * 0.86);
    final dark = shiftColor(color, -0.22);
    canvas
      ..drawOval(
        Rect.fromLTWH(-w * 0.04, h * 0.2, w * 1.08, h * 0.9),
        Paint()..color = const Color(0x331E0B3A),
      )
      ..drawOval(
        face.shift(Offset(0, h * 0.14)).inflate(1.5),
        Paint()..color = dark,
      )
      ..drawOval(face.inflate(1.5), Paint()..color = dark)
      ..drawOval(face, Paint()..color = Colors.white)
      ..drawOval(
        face.deflate(w * 0.065),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [shiftColor(color, 0.13), color],
          ).createShader(face),
      )
      ..drawOval(
        Rect.fromLTWH(w * 0.2, h * 0.09, w * 0.6, h * 0.24),
        Paint()..color = Colors.white.withValues(alpha: locked ? 0.2 : 0.32),
      );
  }

  @override
  bool shouldRepaint(_NodePainter old) =>
      old.color != color || old.locked != locked;
}

class _GemBadge extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => paintGem(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_GemBadge old) => false;
}
