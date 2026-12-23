import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../game/game_state.dart';
import '../l10n/l10n.dart';
import 'block_face.dart';
import 'dialogs.dart';
import 'game_icons.dart';
import 'game_screen.dart';
import 'journey_screen.dart';
import 'spin_wheel.dart';
import 'themes_screen.dart';
import 'widgets.dart';

/// Main menu, laid out like the genre leaders: brand and mascots on top, the two mode
/// buttons as the only big actions (in the thumb zone), and everything else as
/// small icons along the bottom. It always fits on one screen, with sizes
/// taken from the screen's own proportions.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  /// The session in which the daily reward was last offered.
  DateTime? _promptedSession;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Returning players get the daily reward pop-up once per session. Brand
    // new players don't: their first session should be pure play.
    // Subscribes to the profile, so coming back the next day (with the app
    // still in memory) offers that day's reward too.
    final app = AppScope.of(context);
    if (_promptedSession == app.profile.sessionStart) return;
    // Mid-game: wait until the player is back on this screen.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    _promptedSession = app.profile.sessionStart;
    if (app.profile.gamesPlayed > 0 &&
        app.profile.claimableDailyDay() != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showDailyReward(context);
      });
    }
  }

  Future<void> _play({required bool resume}) async {
    final app = AppScope.read(context);
    if (!resume) {
      final saved = GameState.fromJson(app.profile.savedGame);
      if (saved != null) {
        if (saved.movesMade >= GameState.worthKeepingMoves) {
          final l = context.l10n;
          final yes = await confirmDiscard(
            context,
            title: l.newGameTitle,
            body: l.newGameBody,
            action: l.newClassicGame,
          );
          if (!yes) return;
        }
        await app.profile.bankAbandonedGame(
          score: saved.score,
          lines: saved.linesClearedTotal,
        );
      } else {
        await app.profile.clearSavedGame();
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) => GameScreen(resume: resume),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  void _open(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ThemedBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              // In very short windows (e.g. split screen) lay out as if the
              // screen were 520 tall and let it scroll, instead of squashing.
              // Landscape windows: the whole menu gets a little smaller
              // instead of being squeezed.
              final full = 660 * uiScale(context);
              if (box.maxHeight < full && box.maxWidth > box.maxHeight) {
                final width = box.maxWidth * full / box.maxHeight;
                return FittedBox(
                  child: SizedBox(
                    width: width,
                    height: full,
                    child: _menu(context, width, full),
                  ),
                );
              }
              const minHeight = 520.0;
              if (box.maxHeight < minHeight) {
                return SingleChildScrollView(
                  child: SizedBox(
                    height: minHeight,
                    child: _menu(context, box.maxWidth, minHeight),
                  ),
                );
              }
              return _menu(context, box.maxWidth, box.maxHeight);
            },
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context, double maxWidth, double h) {
    final app = AppScope.of(context);
    final theme = app.theme;
    final p = app.profile;
    final s = uiScale(context);
    final w = min(maxWidth, 440 * s);
    // Proportions from the screen itself, clamped for tiny phones
    // and tablets.
    final title = min(w * 0.155, h * 0.085).clamp(34.0, 84.0);
    // The mascots take what is left after everything that has a fixed size.
    final rest = h * 0.91 - title * 2.15 - 352 * s;
    final logo = min(h * 0.2, rest).clamp(44.0, 200.0);
    final buttonWidth = min(w - 48, 340 * s);

    return Center(
      child: SizedBox(
        width: w,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(16, 10 * s, 16, 0),
              child: Row(
                children: [
                  const CoinChip(),
                  const Spacer(),
                  RoundIconButton(
                    icon: Icons.settings_rounded,
                    tooltip: context.l10n.settings,
                    onPressed: () => showSettings(context),
                  ),
                ],
              ),
            ),
            const Spacer(flex: 3),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: GameLogo(size: title),
              ),
            ),
            SizedBox(height: h * 0.02),
            // Only the mascots are redrawn while they hop.
            RepaintBoundary(child: _Mascots(height: logo)),
            SizedBox(height: h * 0.02),
            HudPill(
              icon: GameIcon.trophy,
              child: Text(
                '${p.bestScore}',
                style: TextStyle(
                  fontSize: 18 * s,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
            ),
            const Spacer(flex: 4),
            SizedBox(
              width: buttonWidth,
              child: SoftButton(
                label: p.hasSavedGame
                    ? context.l10n.continueClassic
                    : context.l10n.classic,
                icon: Icons.play_arrow_rounded,
                large: true,
                color: ActionColor.play,
                onPressed: () => _play(resume: p.hasSavedGame),
              ),
            ),
            SizedBox(height: h * 0.02),
            SizedBox(
              width: buttonWidth,
              child: SoftButton(
                label: context.l10n.journeyLevel(p.journeyLevel),
                icon: Icons.map_rounded,
                large: true,
                onPressed: () => _open(const JourneyScreen()),
              ),
            ),
            SizedBox(
              height: 40 * s,
              child: p.hasSavedGame
                  ? TextButton(
                      onPressed: () => _play(resume: false),
                      child: Text(
                        context.l10n.newClassicGame,
                        style: TextStyle(
                          color: theme.text,
                          fontSize: 15 * s,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    )
                  : null,
            ),
            const Spacer(flex: 2),
            Row(
              children: [
                Expanded(
                  child: _FeatureIcon(
                    icon: GameIcon.gift,
                    label: context.l10n.daily,
                    badge: p.claimableDailyDay() != null,
                    onTap: () => showDailyReward(context),
                  ),
                ),
                Expanded(
                  child: _FeatureIcon(
                    icon: GameIcon.wheel,
                    label: context.l10n.spin,
                    badge: p.freeSpinAvailable,
                    onTap: () => showDailySpin(context),
                  ),
                ),
                Expanded(
                  child: _FeatureIcon(
                    icon: GameIcon.target,
                    label: context.l10n.goals,
                    badge: false,
                    onTap: () => showGoals(context),
                  ),
                ),
                Expanded(
                  child: _FeatureIcon(
                    icon: GameIcon.palette,
                    label: context.l10n.themes,
                    badge: false,
                    onTap: () => _open(const ThemesScreen()),
                  ),
                ),
              ],
            ),
            SizedBox(height: h * 0.03),
          ],
        ),
      ),
    );
  }
}

/// Tile with a picture, a label and an optional "ready" dot.
class _FeatureIcon extends StatelessWidget {
  const _FeatureIcon({
    required this.icon,
    required this.label,
    required this.badge,
    required this.onTap,
  });

  final GameIcon icon;
  final String label;
  final bool badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = app.theme;
    final s = uiScale(context);
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: () {
          app.tap();
          onTap();
        },
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Container(
              width: 76 * s,
              height: 80 * s,
              padding: EdgeInsets.symmetric(horizontal: 6 * s),
              decoration: floatingDecoration(theme, 24 * s),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  GameIconView(icon, size: 40 * s),
                  SizedBox(height: 3 * s),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13.5 * s,
                        height: 1.2,
                        fontWeight: FontWeight.w700,
                        color: theme.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (badge)
              Positioned(
                right: 2 * s,
                top: -4 * s,
                child: Container(
                  width: 18 * s,
                  height: 18 * s,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53950),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The game's name in big letters. The "o" of Block is a living block.
class GameLogo extends StatelessWidget {
  const GameLogo({super.key, required this.size});

  static const name = 'Block Royale';

  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final ink = theme.dark ? const Color(0xFF6B35B8) : theme.ink;
    Widget letters(String text, Color fill, double k) => Text(
      text,
      textScaler: TextScaler.noScaling,
      style: gameText(
        size * k,
        ink: ink,
        fill: fill,
        outline: 0.055,
      ).copyWith(fontFamily: 'Fredoka', height: 1),
    );
    return Semantics(
      label: name,
      header: true,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              letters('Bl', Colors.white, 1),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  size * 0.05,
                  size * 0.2,
                  size * 0.06,
                  0,
                ),
                child: BlockView(
                  size: size * 0.66,
                  color: theme.blocks[3],
                  look: 3,
                ),
              ),
              letters('ck', Colors.white, 1),
            ],
          ),
          Transform.translate(
            offset: Offset(0, -size * 0.06),
            child: letters('Royale', const Color(0xFFFFD23C), 1.12),
          ),
        ],
      ),
    );
  }
}

/// Three blocks that take turns hopping. Tap one and it jumps for joy.
class _Mascots extends StatefulWidget {
  const _Mascots({required this.height});
  final double height;

  @override
  State<_Mascots> createState() => _MascotsState();
}

class _MascotsState extends State<_Mascots> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4200),
  )..repeat();

  /// The jump after a tap.
  late final AnimationController _jump = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 620),
  );
  int? _happy;

  @override
  void dispose() {
    _c.dispose();
    _jump.dispose();
    super.dispose();
  }

  void _poke(int i) {
    AppScope.read(context).tap();
    setState(() => _happy = i);
    _jump.forward(from: 0).whenCompleteOrCancel(() {
      if (mounted && !_jump.isAnimating) setState(() => _happy = null);
    });
  }

  Widget _block(int i, double size, Color color, int look) {
    return GestureDetector(
      onTap: () => _poke(i),
      child: AnimatedBuilder(
        animation: Listenable.merge([_c, _jump]),
        child: BlockView(
          size: size,
          color: color,
          look: look,
          mood: _happy == i ? FaceMood.joy : FaceMood.awake,
        ),
        builder: (context, child) {
          // Each block gets a third of the cycle: squash, hop, land.
          final t = ((_c.value * 3 - i) % 3).clamp(0.0, 1.0);
          final poked = _happy == i;
          final hop = poked
              ? sin(pi * _jump.value) * 2.2
              : t < 1
              ? sin(pi * t)
              : 0.0;
          final breathe = sin(_c.value * 4 * pi + i);
          final squash = 1 + 0.02 * breathe + 0.05 * hop;
          return Transform.translate(
            offset: Offset(0, -hop * size * 0.16),
            child: Transform(
              alignment: Alignment.bottomCenter,
              transform: Matrix4.diagonal3Values(2 - squash, squash, 1),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final blocks = AppScope.of(context).theme.blocks;
    final h = widget.height, big = h * 0.74, small = h * 0.52;
    return SizedBox(
      height: h,
      width: big + small * 2,
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Positioned(
            left: small * 0.08,
            bottom: 0,
            child: _block(0, small, blocks[6], 6),
          ),
          Positioned(
            right: small * 0.08,
            bottom: 0,
            child: _block(2, small, blocks[1], 1),
          ),
          Positioned(
            bottom: 0,
            child: _block(1, big, BlockFace.hero, BlockFace.heroLook),
          ),
        ],
      ),
    );
  }
}
