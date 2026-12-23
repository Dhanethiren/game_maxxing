import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import 'block_face.dart';
import 'block_painter.dart';
import 'game_icons.dart';
import 'game_theme.dart';
import 'scenery.dart';

/// Shifts a colour's lightness (-1..1) for highlights and shadows.
Color shiftColor(Color c, double amount) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + amount).clamp(0.0, 1.0)).toColor();
}

/// WCAG contrast ratio between two opaque colours (1..21).
double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// White where it can be read on [background], otherwise a very dark shade of
/// the same hue (e.g. on gold buttons).
Color onColor(Color background) {
  if (contrast(Colors.white, background) >= 3) return Colors.white;
  final hsl = HSLColor.fromColor(background);
  return hsl
      .withSaturation(min(hsl.saturation, 0.6))
      .withLightness(0.16)
      .toColor();
}

/// [color] made darker or lighter until text in it reads well (4.5:1) on
/// [background].
Color readableOn(Color color, Color background) {
  final step = background.computeLuminance() > 0.4 ? -0.02 : 0.02;
  var c = color;
  for (var i = 0; i < 40 && contrast(c, background) < 4.5; i++) {
    c = shiftColor(c, step);
  }
  return c;
}

/// The colours buttons mean: play or go on, and watch an ad for a reward.
abstract final class ActionColor {
  static const play = Color(0xFF16A35F);
  static const reward = Color(0xFFFFC53D);
}

/// Soft, wide shadow under cards and buttons: they float instead of being
/// outlined.
List<BoxShadow> liftShadow(Color tint, {double strength = 1}) => [
  BoxShadow(
    color: tint.withValues(alpha: 0.2 * strength),
    blurRadius: 20 * strength,
    offset: Offset(0, 8 * strength),
  ),
  BoxShadow(
    color: Colors.black.withValues(alpha: 0.05 * strength),
    blurRadius: 4,
    offset: const Offset(0, 1),
  ),
];

/// The game's lettering: a light fill with a dark outline and a drop edge, so
/// it reads on any scene.
TextStyle gameText(
  double size, {
  required Color ink,
  Color fill = Colors.white,
  double outline = 0.07,
}) {
  final o = size * outline;
  return TextStyle(
    fontFamily: GameFont.family,
    fontSize: size,
    height: 1.1,
    fontWeight: FontWeight.w700,
    color: fill,
    shadows: [
      Shadow(color: ink, offset: Offset(0, o * 2.1)),
      for (var i = 0; i < 12; i++)
        Shadow(
          color: ink,
          offset: Offset(cos(i * pi / 6), sin(i * pi / 6)) * o,
        ),
    ],
  );
}

/// The painted world of the current theme. [quiet] softens it behind the
/// board. Painted once per size (no per-frame cost).
class ThemedBackground extends StatelessWidget {
  const ThemedBackground({super.key, required this.child, this.quiet = false});

  final Widget child;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: SceneryPainter(theme, quiet: quiet),
            isComplex: true,
          ),
        ),
        child,
      ],
    );
  }
}

/// A single living block. It blinks and glances around while it is awake.
class BlockView extends StatelessWidget {
  const BlockView({
    super.key,
    required this.size,
    required this.color,
    required this.look,
    this.mood = FaceMood.awake,
  });

  /// The game's mascot.
  const BlockView.hero({
    super.key,
    required this.size,
    this.mood = FaceMood.awake,
  }) : color = BlockFace.hero,
       look = BlockFace.heroLook;

  final double size;
  final Color color;

  /// Which character it is (see [BlockFace]).
  final int look;
  final FaceMood mood;

  @override
  Widget build(BuildContext context) {
    Widget art(FaceMood m, [Offset gaze = Offset.zero]) => PieceArt(
      cells: const [(0, 0)],
      color: color,
      cellSize: size,
      face: (0, 0),
      look: look,
      mood: m,
      gaze: gaze,
    );
    return ExcludeSemantics(
      child: mood == FaceMood.awake || mood == FaceMood.sad
          ? Living(
              offset: look,
              builder: (_, closed, gaze) =>
                  art(closed ? FaceMood.blink : mood, gaze),
            )
          : art(mood),
    );
  }
}

/// A screen's title in a quiet capsule, matching the other top bar controls.
class TitlePill extends StatelessWidget {
  const TitlePill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      height: 44 * s,
      padding: EdgeInsets.symmetric(horizontal: 22 * s),
      decoration: floatingDecoration(theme, 22 * s),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          maxLines: 1,
          style: TextStyle(
            fontSize: 20 * s,
            fontWeight: FontWeight.w700,
            color: theme.text,
          ),
        ),
      ),
    );
  }
}

/// The block that looks over the top edge of a pop-up.
class Peek {
  const Peek({
    this.color = BlockFace.hero,
    this.look = BlockFace.heroLook,
    this.mood = FaceMood.awake,
  });

  final Color color;
  final int look;
  final FaceMood mood;
}

/// Pop-up card: one clean surface with big corners, a soft tint at the top
/// and, if given, a block holding on to its edge.
class PopCard extends StatelessWidget {
  const PopCard({
    super.key,
    required this.title,
    required this.child,
    this.peek,
    this.tint,
    this.scrollable = false,
  });

  final String title;
  final Widget child;
  final Peek? peek;

  /// Colour of the soft glow behind the title.
  final Color? tint;

  /// The content scrolls inside the card when it doesn't fit.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    // Short windows need the room for the content.
    final peek = MediaQuery.sizeOf(context).height > 560 * s ? this.peek : null;
    final inner = EdgeInsets.fromLTRB(22 * s, 14 * s, 22 * s, 22 * s);
    final block = 88 * s;

    final card = Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34 * s),
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0, 0.5],
              colors: [
                Color.lerp(
                  theme.card,
                  tint ?? theme.accent,
                  theme.dark ? 0.22 : 0.16,
                )!,
                theme.card,
              ],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF12062B).withValues(alpha: 0.35),
                blurRadius: 40 * s,
                offset: Offset(0, 18 * s),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(height: (peek == null ? 24 : 28) * s),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 22 * s),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 27 * s,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: theme.text,
                    ),
                  ),
                ),
              ),
              if (scrollable)
                Flexible(
                  child: SingleChildScrollView(padding: inner, child: child),
                )
              else
                Padding(padding: inner, child: child),
            ],
          ),
        ),
        if (peek != null)
          Positioned(
            top: -9 * s,
            child: CustomPaint(
              size: Size(block * 0.94, 20 * s),
              painter: _HandsPainter(peek.color),
            ),
          ),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (peek != null)
          SizedBox(
            height: block * 0.8,
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: 0,
              maxHeight: block * 1.2,
              child: BlockView(
                size: block,
                color: peek.color,
                look: peek.look,
                mood: peek.mood,
              ),
            ),
          ),
        if (scrollable) Flexible(child: card) else card,
      ],
    );
  }
}

/// Two little hands on the edge of a card.
class _HandsPainter extends CustomPainter {
  _HandsPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    for (final left in const [true, false]) {
      final rect = Rect.fromLTWH(left ? w * 0.04 : w * 0.72, 0, w * 0.24, h);
      final hand = RRect.fromRectAndRadius(rect, Radius.circular(h * 0.5));
      canvas
        ..drawRRect(
          hand.shift(Offset(0, h * 0.14)),
          Paint()..color = const Color(0x33200A30),
        )
        ..drawRRect(
          hand,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(color, Colors.white, 0.35)!, color],
            ).createShader(rect),
        );
      // Fingers.
      final line = Paint()
        ..color = Color.lerp(color, const Color(0xFF5A1040), 0.35)!
        ..strokeWidth = h * 0.07
        ..strokeCap = StrokeCap.round;
      for (final x in const [0.36, 0.64]) {
        final dx = rect.left + rect.width * x;
        canvas.drawLine(Offset(dx, h * 0.55), Offset(dx, h * 0.86), line);
      }
    }
  }

  @override
  bool shouldRepaint(_HandsPainter old) => old.color != color;
}

/// Progress bar in a soft groove.
class SoftProgress extends StatelessWidget {
  const SoftProgress({
    super.key,
    required this.value,
    required this.color,
    required this.height,
    this.width,
  });

  final double value;
  final Color color;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Color.lerp(theme.card, theme.text, 0.14),
        borderRadius: BorderRadius.circular(height),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height),
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}

/// Solid capsule button with a soft glow, tap sound and haptic. It sinks a
/// little when pressed.
class SoftButton extends StatefulWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.picture,
    this.color,
    this.large = false,
    this.outlined = false,
    this.minWidth = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// One of the game's own pictures instead of [icon].
  final GameIcon? picture;
  final Color? color;
  final bool large;

  /// Secondary style: a quiet tint with coloured text.
  final bool outlined;

  /// Smallest width on a 390dp phone (scales with the screen).
  final double minWidth;

  @override
  State<SoftButton> createState() => _SoftButtonState();
}

class _SoftButtonState extends State<SoftButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final theme = app.theme;
    final s = uiScale(context);
    final enabled = widget.onPressed != null;
    final secondary = widget.outlined;
    final color = widget.color ?? (secondary ? theme.accent : theme.ribbon);
    final base = secondary
        ? Color.lerp(theme.card, color, theme.dark ? 0.24 : 0.13)!
        : color;
    final fg = secondary ? readableOn(color, base) : onColor(color);
    final height = (widget.large ? 60.0 : 50.0) * s;
    final lip = secondary ? 0.0 : 4 * s;
    final radius = BorderRadius.circular(height * 0.42);

    final face = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: 22 * s),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: secondary
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [shiftColor(color, 0.045), color],
              ),
        color: secondary ? base : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.picture case final picture?) ...[
            GameIconView(picture, size: (widget.large ? 32 : 26) * s),
            SizedBox(width: 7 * s),
          ] else if (widget.icon != null) ...[
            Icon(widget.icon, color: fg, size: (widget.large ? 29 : 23) * s),
            SizedBox(width: 8 * s),
          ],
          // Long (e.g. translated) labels shrink to fit instead of being cut.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.label,
                maxLines: 1,
                style: TextStyle(
                  color: fg,
                  fontSize: (widget.large ? 23 : 18) * s,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: enabled ? (_) => setState(() => _down = true) : null,
        onTapCancel: () => setState(() => _down = false),
        onTapUp: enabled ? (_) => setState(() => _down = false) : null,
        onTap: enabled
            ? () {
                app.tap();
                widget.onPressed!();
              }
            : null,
        child: AnimatedOpacity(
          opacity: !enabled
              ? (secondary ? 0.9 : 0.5)
              : secondary && _down
              ? 0.7
              : 1,
          duration: const Duration(milliseconds: 150),
          child: Stack(
            // The face gets the same width constraints as the button, so a
            // full-width button has a full-width face.
            fit: StackFit.passthrough,
            children: [
              // The lower edge, a shade darker, and the glow under it.
              if (!secondary)
                Positioned.fill(
                  top: lip,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: shiftColor(color, -0.09),
                      borderRadius: radius,
                      boxShadow: _down || !enabled
                          ? null
                          : [
                              BoxShadow(
                                color: color.withValues(alpha: 0.32),
                                blurRadius: 14 * s,
                                offset: Offset(0, 6 * s),
                              ),
                            ],
                    ),
                  ),
                ),
              AnimatedContainer(
                constraints: BoxConstraints(minWidth: widget.minWidth * s),
                duration: const Duration(milliseconds: 70),
                margin: EdgeInsets.only(
                  top: _down ? lip * 0.75 : 0,
                  bottom: _down ? lip * 0.25 : lip,
                ),
                child: face,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Light surface for controls that float over a scene.
BoxDecoration floatingDecoration(GameTheme theme, double radius) =>
    BoxDecoration(
      color: (theme.dark ? shiftColor(theme.card, 0.1) : theme.card).withValues(
        alpha: 0.95,
      ),
      borderRadius: BorderRadius.circular(radius),
      boxShadow: liftShadow(theme.ink),
    );

/// Capsule for numbers on top of a scene.
class HudPill extends StatelessWidget {
  const HudPill({super.key, required this.icon, required this.child});

  final GameIcon icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      height: 38 * s,
      padding: EdgeInsets.only(left: 7 * s, right: 15 * s),
      decoration: floatingDecoration(theme, 19 * s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameIconView(icon, size: 25 * s),
          SizedBox(width: 7 * s),
          child,
        ],
      ),
    );
  }
}

class CoinChip extends StatelessWidget {
  const CoinChip({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: app.profile.coins.toDouble()),
      duration: const Duration(milliseconds: 600),
      builder: (context, v, _) => HudPill(
        icon: GameIcon.coin,
        child: Text(
          '${v.round()}',
          style: TextStyle(
            fontSize: 17 * s,
            fontWeight: FontWeight.w700,
            color: app.theme.text,
          ),
        ),
      ),
    );
  }
}

/// Card on top of a scene.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding,
    this.solid = false,
  });

  /// Opaque: nothing behind the panel shows through.
  final bool solid;

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      width: double.infinity,
      padding: padding ?? EdgeInsets.all(16 * s),
      decoration: BoxDecoration(
        color: theme.card.withValues(alpha: solid ? 1 : 0.94),
        borderRadius: BorderRadius.circular(26 * s),
        boxShadow: liftShadow(theme.ink),
      ),
      child: child,
    );
  }
}

/// Small tinted box inside a card: a statistic, a prize, a day.
class TintBox extends StatelessWidget {
  const TintBox({super.key, required this.child, this.color, this.padding});

  final Widget child;
  final Color? color;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      padding:
          padding ?? EdgeInsets.symmetric(horizontal: 13 * s, vertical: 7 * s),
      decoration: BoxDecoration(
        color: Color.lerp(
          theme.card,
          color ?? theme.accent,
          theme.dark ? 0.2 : 0.11,
        ),
        borderRadius: BorderRadius.circular(16 * s),
      ),
      child: child,
    );
  }
}

/// Round icon button for top bars.
class RoundIconButton extends StatefulWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  State<RoundIconButton> createState() => _RoundIconButtonState();
}

class _RoundIconButtonState extends State<RoundIconButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    return Tooltip(
      message: widget.tooltip ?? '',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onPressed == null
            ? null
            : () {
                app.tap();
                widget.onPressed!();
              },
        child: AnimatedScale(
          scale: _down ? 0.9 : 1,
          duration: const Duration(milliseconds: 80),
          child: Container(
            width: 46 * s,
            height: 46 * s,
            decoration: floatingDecoration(app.theme, 23 * s),
            child: Icon(widget.icon, size: 25 * s, color: app.theme.text),
          ),
        ),
      ),
    );
  }
}
