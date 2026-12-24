import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/screen_watcher.dart';
import '../game/level.dart';
import '../l10n/l10n.dart';
import 'game_screen.dart';
import 'game_theme.dart';
import 'widgets.dart';

/// The Journey map: a winding road that starts at the bottom with level 1 and
/// climbs through a new land every ten levels.
///
/// The world is a set of pictures (tool/art/journey.py): six lands of ten
/// levels that continue each other without a seam and repeat after level 60.
class JourneyScreen extends StatefulWidget {
  const JourneyScreen({super.key});

  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

/// The measures of the pictures; keep in step with tool/art/journey.py.
abstract final class JourneyMap {
  static const width = 640.0, row = 112.0, swing = 101.0;
  static const lands = 6, perLand = 10;

  /// Levels shown below level 1.
  static const startRows = 3;

  /// Where the road is at [level], left (-) or right (+) of the middle.
  static double roadX(num level) =>
      sin((level - 1) * 2 * pi * 9 / (lands * perLand)) * swing;

  /// The pictures grow with the screen and always cover its width.
  static double scale(BuildContext context) =>
      max(uiScale(context), MediaQuery.sizeOf(context).width / width);

  static String asset(int land) => 'assets/art/map_${land % lands}.webp';
}

class _JourneyScreenState extends State<JourneyScreen>
    with SingleTickerProviderStateMixin {
  /// The next level glows gently.
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );
  ScrollController? _scroll;

  double get _row => JourneyMap.row * JourneyMap.scale(context);

  /// Ground below level 1 (behind the play button) and sky above the last.
  double get _foot => min(
    122 * uiScale(context) + MediaQuery.paddingOf(context).bottom,
    _row * JourneyMap.startRows,
  );
  double get _head =>
      210 * uiScale(context) + MediaQuery.paddingOf(context).top;

  /// Scroll offset with [level] a little below the middle of the screen.
  double _offsetOf(int level) => max(
    0,
    _foot + (level - 0.5) * _row - MediaQuery.sizeOf(context).height * 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respect the phone's "reduce motion" setting.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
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
        settings: const ScreenName('game'),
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
    // The land the player is in, and the next one to look forward to.
    final lands = (current - 1) ~/ JourneyMap.perLand + 2;

    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: ListView.builder(
              controller: _scroll,
              reverse: true,
              padding: EdgeInsets.zero,
              itemCount: lands + 2,
              itemExtentBuilder: (i, _) => i > lands + 1
                  ? null
                  : i == 0
                  ? _foot
                  : i == lands + 1
                  ? _head
                  : _row * JourneyMap.perLand,
              itemBuilder: (context, i) {
                if (i == 0) {
                  return const _Ground(
                    'assets/art/map_start.webp',
                    rows: JourneyMap.startRows,
                    align: Alignment.topCenter,
                  );
                }
                if (i == lands + 1) return _MapEnd(lands);
                return _Land(
                  i - 1,
                  current: current,
                  stars: stars,
                  pulse: _pulse,
                  onTap: _preview,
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
                    padding: EdgeInsets.fromLTRB(12 * s, 10 * s, 12 * s, 0),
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
                              child: Center(child: TitlePill(l.journey)),
                            ),
                            const CoinChip(),
                          ],
                        ),
                        if (p.journeyWinStreak > 0)
                          Padding(
                            padding: EdgeInsets.only(top: 8 * s),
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
                  padding: EdgeInsets.fromLTRB(24 * s, 0, 24 * s, 18 * s),
                  child: SizedBox(
                    width: 320 * s,
                    child: SoftButton(
                      label: l.playLevel(current),
                      icon: Icons.play_arrow_rounded,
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
      decoration: floatingDecoration(theme, 18 * s),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 14 * s,
          fontWeight: FontWeight.w500,
          color: theme.text,
        ),
      ),
    );
  }
}

/// Pop-up with the goal of a level. True when the player wants to play it.
Future<bool> showLevelIntro(BuildContext context, int number) async {
  final level = LevelSpec.generate(number);
  final play = await showSoftDialog<bool>(context, name: 'level_intro', (
    context,
  ) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    final l = context.l10n;
    final stars = app.profile.journeyStars[number] ?? 0;
    return DialogFrame(
      title: l.levelLabel(number),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              GameIconView(
                i < stars ? GameIcon.star : GameIcon.starEmpty,
                size: (i == 1 ? 66 : 52) * s,
              ),
          ],
        ),
        SizedBox(height: 14 * s),
        TintBox(
          padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 10 * s),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GameIconView(
                level.goal == LevelGoal.gems ? GameIcon.gem : GameIcon.target,
                size: 34 * s,
              ),
              SizedBox(width: 10 * s),
              Flexible(
                child: Text(
                  level.goalTextIn(l),
                  style: TextStyle(
                    fontSize: 18 * s,
                    fontWeight: FontWeight.w700,
                    color: app.theme.text,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: 20 * s),
        SoftButton(
          label: l.playLevel(number),
          icon: Icons.play_arrow_rounded,
          large: true,
          onPressed: () => Navigator.pop(context, true),
        ),
        SizedBox(height: 4 * s),
        QuietButton(
          label: l.close,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
  });
  return play ?? false;
}

// ------------------------------------------------------------------- the map

/// The evening version of the map for the dark theme: the same pictures,
/// dimmed and cooled, so the screen isn't glaring at night.
Color? _dusk(BuildContext context) =>
    AppScope.of(context).theme.dark ? const Color(0xFF6A70C8) : null;

/// A piece of the painted world, at its own scale, with whatever doesn't fit
/// cut off at the sides (and below or above, see [align]).
class _Ground extends StatelessWidget {
  const _Ground(
    this.asset, {
    this.rows = JourneyMap.perLand,
    this.align = Alignment.center,
  });

  final String asset;
  final int rows;
  final Alignment align;

  @override
  Widget build(BuildContext context) {
    final k = JourneyMap.scale(context);
    return ClipRect(
      // One pixel more on both sides: neighbours overlap instead of leaving a
      // hairline between them.
      clipper: const _Overlap(),
      child: OverflowBox(
        alignment: align,
        minWidth: 0,
        minHeight: 0,
        maxWidth: double.infinity,
        maxHeight: double.infinity,
        child: Image.asset(
          asset,
          width: JourneyMap.width * k,
          height: rows * JourneyMap.row * k + 1,
          fit: BoxFit.fill,
          color: _dusk(context),
          colorBlendMode: BlendMode.modulate,
          gaplessPlayback: true,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => SizedBox(
            width: JourneyMap.width * k,
            height: rows * JourneyMap.row * k,
            child: const ColoredBox(color: Color(0xFFB9E3A5)),
          ),
        ),
      ),
    );
  }
}

class _Overlap extends CustomClipper<Rect> {
  const _Overlap();
  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, -0.5, size.width, size.height + 0.5);
  @override
  bool shouldReclip(_Overlap old) => false;
}

/// Ten levels: their ground and their buttons.
class _Land extends StatelessWidget {
  const _Land(
    this.index, {
    required this.current,
    required this.stars,
    required this.pulse,
    required this.onTap,
  });

  final int index;
  final int current;
  final Map<int, int> stars;
  final Animation<double> pulse;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final k = JourneyMap.scale(context);
    final box = 104 * uiScale(context);
    return LayoutBuilder(
      builder: (context, size) => Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: RepaintBoundary(child: _Ground(JourneyMap.asset(index))),
          ),
          for (var i = 0; i < JourneyMap.perLand; i++)
            if (index * JourneyMap.perLand + i + 1 case final n)
              Positioned(
                left: size.maxWidth / 2 + JourneyMap.roadX(n) * k - box / 2,
                bottom: (i + 0.5) * JourneyMap.row * k - box / 2,
                width: box,
                height: box,
                child: _LevelNode(
                  number: n,
                  current: current,
                  stars: stars[n] ?? 0,
                  pulse: pulse,
                  onTap: n <= current ? () => onTap(n) : null,
                ),
              ),
        ],
      ),
    );
  }
}

/// The road goes on, but clouds still hide what comes.
class _MapEnd extends StatelessWidget {
  const _MapEnd(this.land);
  final int land;

  @override
  Widget build(BuildContext context) {
    final k = JourneyMap.scale(context);
    final dusk = _dusk(context);
    final mist = dusk == null
        ? const Color(0xFFF3F6FF)
        : const Color(0xFF656CC8);
    return Stack(
      children: [
        Positioned.fill(
          child: _Ground(JourneyMap.asset(land), align: Alignment.bottomCenter),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0, 0.45, 0.8],
                colors: [mist, mist, mist.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 200 * k,
          child: OverflowBox(
            maxWidth: JourneyMap.width * k,
            minWidth: JourneyMap.width * k,
            child: Image.asset(
              'assets/art/map_clouds.webp',
              fit: BoxFit.fill,
              color: dusk,
              colorBlendMode: BlendMode.modulate,
              width: JourneyMap.width * k,
              height: 200 * k,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      ],
    );
  }
}

/// One level on the road: a button like all the others.
class _LevelNode extends StatelessWidget {
  const _LevelNode({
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
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final isNow = number == current, locked = number > current;
    final size = (isNow ? 72 : 58) * s;
    final gem = LevelSpec.generate(number).goal == LevelGoal.gems;
    // At night the finished levels are lit and the rest of the road is dark.
    final (face, edge, ink) = locked
        ? theme.dark
              ? (theme.card, tone(theme.card, -0.1), const Color(0xFFB9AEE0))
              : (
                  const Color(0xFFF1EFF8),
                  const Color(0xFFCBC6DF),
                  const Color(0xFF77719A),
                )
        : isNow
        ? (theme.action, tone(theme.action, -0.12, 1.05), Colors.white)
        : (
            Colors.white,
            const Color(0xFFD5CFF0),
            readableOn(theme.accent, Colors.white),
          );

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        if (isNow)
          // A soft ring that swells and fades around the next level.
          IgnorePointer(
            child: AnimatedBuilder(
              animation: pulse,
              builder: (_, _) {
                final v = Curves.easeInOut.transform(pulse.value);
                return Container(
                  width: size + (10 + 10 * v) * s,
                  height: size + (8 + 10 * v) * s,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.75 - 0.35 * v),
                    borderRadius: BorderRadius.circular((28 + 4 * v) * s),
                  ),
                );
              },
            ),
          ),
        PressCap(
          label: context.l10n.levelLabel(number),
          onPressed: onTap,
          face: face,
          edge: edge,
          radius: size * 0.36,
          lip: 5 * s,
          child: SizedBox(
            width: size,
            height: size - 5 * s,
            child: Padding(
              padding: EdgeInsets.all(8 * s),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$number',
                  style: TextStyle(
                    fontSize: (isNow ? 30 : 24) * s,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: ink,
                  ),
                ),
              ),
            ),
          ),
        ),
        if (gem)
          Positioned(
            right: (isNow ? 6 : 12) * s,
            top: (isNow ? 4 : 10) * s,
            child: IgnorePointer(
              child: GameIconView(GameIcon.gem, size: 32 * s),
            ),
          ),
        if (number < current)
          Positioned(
            bottom: 2 * s,
            child: IgnorePointer(
              child: Row(
                children: [
                  for (var i = 0; i < 3; i++)
                    Padding(
                      padding: EdgeInsets.only(top: i == 1 ? 5 * s : 0),
                      child: GameIconView(
                        i < stars ? GameIcon.star : GameIcon.starEmpty,
                        size: 23 * s,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
