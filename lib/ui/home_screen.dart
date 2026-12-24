import 'dart:math';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/screen_watcher.dart';
import '../game/game_state.dart';
import '../l10n/l10n.dart';
import 'art.dart';
import 'dialogs.dart';
import 'game_screen.dart';
import 'journey_screen.dart';
import 'spin_wheel.dart';
import 'themes_screen.dart';
import 'widgets.dart';

/// Main menu, laid out like the genre leaders: the name on top, the two mode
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
    final inFront = ModalRoute.of(context)?.isCurrent ?? true;
    if (app.cloud.takeNews(playing: !inFront)) {
      // Whatever was open belongs to the progress of before.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
        showWelcomeBack(context);
      });
      return;
    }
    // Mid-game: wait until the player is back on this screen. (New players
    // come here only after their first game, see WelcomeScreen, and that is
    // still their first session.)
    if (!inFront && app.profile.gamesPlayed > 0) return;
    if (_promptedSession == app.profile.sessionStart) return _ask();
    _promptedSession = app.profile.sessionStart;
    if (app.profile.gamesPlayed > 0 &&
        app.profile.claimableDailyDay() != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showDailyReward(context, byItself: true);
      });
    }
  }

  bool _asking = false;

  /// Back on this screen after a game, with nothing else open: asks where the
  /// law wants a yes before statistics are sent (Europe), or reminds the
  /// player to save the progress. Never both at once.
  void _ask() {
    final app = AppScope.read(context);
    final stats = app.profile.gamesPlayed > 0 && app.stats.shouldAsk;
    if (_asking || !(stats || app.cloud.shouldRemind)) return;
    _asking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        if (stats) {
          await showStatsQuestion(context);
        } else {
          app.cloud.reminded();
          await showSaveProgress(context, byItself: true);
        }
      }
      _asking = false;
    });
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
        if (saved.movesMade > 0) app.stats.gameEnd(saved, 'given_up');
        await app.profile.bankAbandonedGame(
          score: saved.score,
          lines: saved.linesClearedTotal,
        );
      } else {
        await app.profile.clearSavedGame();
      }
    }
    if (!mounted) return;
    await Navigator.of(context).push(gameRoute(GameScreen(resume: resume)));
  }

  void _open(String name, Widget screen) => Navigator.of(context).push(
    MaterialPageRoute<void>(settings: ScreenName(name), builder: (_) => screen),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ThemedBackground(
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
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
              // Too short for it (an unfolded phone, two apps side by side):
              // again a little smaller, so that nothing is cut off. A very
              // short window scrolls.
              final s = uiScale(context), least = 580 * s;
              if (box.maxHeight < least) {
                final scale = max(box.maxHeight / least, 0.65 / s);
                final width = box.maxWidth / scale;
                return SingleChildScrollView(
                  child: SizedBox(
                    height: least * scale,
                    child: FittedBox(
                      child: SizedBox(
                        width: width,
                        height: least,
                        child: _menu(context, width, least),
                      ),
                    ),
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
    // The logo takes what is left after everything that has a fixed size, and
    // never more than the width of the buttons.
    final logo = min(
      w * 0.9,
      (h - 386 * s) * 0.95 / GameLogo.aspect,
    ).clamp(170.0, 500.0);
    final buttonWidth = min(w - 48, 310 * s);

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
                    label: context.l10n.settings,
                    onPressed: () => showSettings(context),
                  ),
                ],
              ),
            ),
            const Spacer(flex: 4),
            GameLogo(width: logo),
            SizedBox(height: 10 * s),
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
            const Spacer(flex: 5),
            SizedBox(
              width: buttonWidth,
              child: SoftButton(
                label: p.hasSavedGame
                    ? context.l10n.continueClassic
                    : context.l10n.classic,
                icon: Icons.play_arrow_rounded,
                large: true,
                onPressed: () => _play(resume: p.hasSavedGame),
              ),
            ),
            SizedBox(height: 13 * s),
            SizedBox(
              width: buttonWidth,
              child: SoftButton(
                label: context.l10n.journeyLevel(p.journeyLevel),
                picture: GameIcon.map,
                kind: ButtonKind.secondary,
                large: true,
                onPressed: () => _open('journey', const JourneyScreen()),
              ),
            ),
            SizedBox(
              height: 50 * s,
              child: p.hasSavedGame
                  ? QuietButton(
                      label: context.l10n.newClassicGame,
                      color: theme.text,
                      onPressed: () => _play(resume: false),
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
                    onTap: () => _open('themes', const ThemesScreen()),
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
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Center(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          PressCap(
            label: label,
            onPressed: onTap,
            face: theme.card,
            edge: theme.cardEdge,
            radius: 22 * s,
            lip: 4 * s,
            child: SizedBox(
              width: 76 * s,
              height: 80 * s,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 6 * s),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GameIconView(icon, size: 44 * s),
                    SizedBox(height: 2 * s),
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
            ),
          ),
          if (badge)
            Positioned(
              right: -4 * s,
              top: -4 * s,
              child: IgnorePointer(
                child: Container(
                  width: 18 * s,
                  height: 18 * s,
                  decoration: BoxDecoration(
                    color: Signal.badge,
                    shape: BoxShape.circle,
                    border: Border.all(color: theme.card, width: 3 * s),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The game's name: letters that close up without a gap. When the app opens
/// they slide into their tray once, the "!" last; then the logo rests.
class GameLogo extends StatefulWidget {
  const GameLogo({super.key, required this.width});

  static const name = 'Blox!';

  /// Height for a width of 1.
  static const aspect = 0.438;

  final double width;

  /// Set once the letters have come together (once per app start).
  static bool _shown = false;

  @override
  State<GameLogo> createState() => _GameLogoState();
}

class _GameLogoState extends State<GameLogo>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1300),
    value: GameLogo._shown ? 1 : 0,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (GameLogo._shown) return;
    GameLogo._shown = true;
    MediaQuery.disableAnimationsOf(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: GameLogo.name,
    header: true,
    child: RepaintBoundary(
      child: CustomPaint(
        size: Size(widget.width, widget.width * GameLogo.aspect),
        painter: LogoPainter(_c, AppScope.of(context).theme.text),
      ),
    ),
  );
}

class LogoPainter extends CustomPainter {
  LogoPainter(this.time, this.color)
    : super(repaint: Listenable.merge([time, Art.loaded]));

  final Animation<double> time;

  /// For the plain name, should the pictures be missing.
  final Color color;

  /// Where one letter ends and the next one begins (tool/art/logo.py).
  static const _cuts = [0.0, 0.3054, 0.3986, 0.6118, 0.8198, 1.0];

  @override
  void paint(Canvas canvas, Size size) {
    final tray = Art.logoTray, letters = Art.logoLetters;
    if (tray == null || letters == null) return _plain(canvas, size);

    void picture(
      ui.Image image, {
      int from = 0,
      int to = 5,
      double dy = 0,
      double opacity = 1,
    }) {
      final a = _cuts[from], b = _cuts[to];
      canvas.drawImageRect(
        image,
        Rect.fromLTRB(
          a * image.width,
          0,
          b * image.width,
          image.height.toDouble(),
        ),
        Rect.fromLTRB(a * size.width, dy, b * size.width, size.height + dy),
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Colors.white.withValues(alpha: opacity.clamp(0, 1)),
      );
    }

    /// Progress of a part of the animation that starts at [start].
    double part(double start, double length) =>
        ((time.value - start) / length).clamp(0.0, 1.0);

    if (time.value >= 1) {
      picture(tray);
      picture(letters);
      return;
    }
    const click = 0.70; // the "!" is home
    final grow = 0.9 + 0.1 * Curves.easeOutBack.transform(part(0, 0.25));
    final knock = sin(pi * part(click, 0.12)) * size.height * 0.014;
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2 + knock)
      ..scale(grow)
      ..translate(-size.width / 2, -size.height / 2);
    picture(tray, opacity: part(0, 0.14));
    for (var i = 0; i < 4; i++) {
      final t = Curves.easeOutCubic.transform(part(0.1 + i * 0.08, 0.27));
      picture(
        letters,
        from: i,
        to: i + 1,
        dy: (t - 1) * size.height * 0.5,
        opacity: t * 2,
      );
    }
    final fall = part(click - 0.17, 0.17);
    picture(
      letters,
      from: 4,
      dy: (Curves.easeInCubic.transform(fall) - 1) * size.height * 0.8,
      opacity: fall * 4,
    );
    final light = part(click, 0.3);
    if (light > 0) {
      final all = Offset.zero & size, w = size.width;
      const none = Color(0x00FFFFFF);
      canvas.saveLayer(all, Paint());
      picture(letters);
      canvas
        ..drawRect(
          all,
          Paint()
            ..blendMode = BlendMode.srcATop
            ..shader =
                const LinearGradient(
                  begin: Alignment(-1, -0.5),
                  end: Alignment(1, 0.5),
                  colors: [none, Color(0xB3FFFFFF), none],
                ).createShader(
                  Rect.fromLTWH(
                    w * (1.5 * light - 0.4),
                    0,
                    w * 0.3,
                    size.height,
                  ),
                ),
        )
        ..restore();
    }
    canvas.restore();
  }

  void _plain(Canvas canvas, Size size) {
    final text = TextPainter(
      text: TextSpan(
        text: GameLogo.name,
        style: TextStyle(
          fontFamily: 'Fredoka',
          fontSize: size.height * 0.8,
          height: 1,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text
      ..paint(canvas, size.center(Offset(-text.width / 2, -text.height / 2)))
      ..dispose();
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.color != color;
}
