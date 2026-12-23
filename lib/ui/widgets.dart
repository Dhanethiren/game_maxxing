import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import 'block_painter.dart';
import 'cub_art.dart';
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

/// Two-layer shadow used across the app: a soft tinted ambient shadow plus a
/// tight contact shadow. This is what makes cards and buttons "lift" off the
/// background instead of looking flat.
List<BoxShadow> liftShadow(Color tint, {double strength = 1}) => [
  BoxShadow(
    color: tint.withValues(alpha: 0.18 * strength),
    blurRadius: 18 * strength,
    offset: Offset(0, 8 * strength),
  ),
  BoxShadow(
    color: Colors.black.withValues(alpha: 0.06 * strength),
    blurRadius: 3,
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

/// A cub: a block with ears and a face that blinks now and then.
class CubView extends StatelessWidget {
  const CubView({
    super.key,
    required this.size,
    required this.color,
    this.mood = CubMood.awake,
    this.blinkOffset = 0,
  });

  final double size;
  final Color color;
  final CubMood mood;
  final int blinkOffset;

  @override
  Widget build(BuildContext context) {
    Widget art(CubMood m) => PieceArt(
      cells: const [(0, 0)],
      color: color,
      cellSize: size,
      face: (0, 0),
      mood: m,
    );
    return ExcludeSemantics(
      child: mood == CubMood.awake
          ? Blinking(
              offset: blinkOffset,
              builder: (_, closed) => art(closed ? CubMood.blink : mood),
            )
          : art(mood),
    );
  }
}

/// A folded ribbon with a title, used on top of panels.
class RibbonTitle extends StatelessWidget {
  const RibbonTitle(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final base = color ?? theme.ribbon;
    return CustomPaint(
      painter: _RibbonPainter(base),
      child: Padding(
        padding: EdgeInsets.fromLTRB(38 * s, 7 * s, 38 * s, 15 * s),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            text,
            maxLines: 1,
            style: gameText(25 * s, ink: shiftColor(base, -0.28)),
          ),
        ),
      ),
    );
  }
}

/// Card with a [RibbonTitle] across its top edge and, if given, a cub or a
/// picture ([hero]) peeking over it.
class RibbonPanel extends StatelessWidget {
  const RibbonPanel({
    super.key,
    required this.title,
    required this.child,
    this.hero,
    this.color,
    this.scrollable = false,
  });

  final String title;
  final Widget child;
  final Widget? hero;
  final Color? color;

  /// The content scrolls inside the card when it doesn't fit.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final inner = EdgeInsets.fromLTRB(14 * s, 8 * s, 14 * s, 12 * s);
    final card = Stack(
      alignment: Alignment.topCenter,
      children: [
        Container(
          width: double.infinity,
          margin: EdgeInsets.only(top: 24 * s, bottom: 8 * s),
          decoration: panelDecoration(theme, s),
          padding: EdgeInsets.fromLTRB(4 * s, 30 * s, 4 * s, 6 * s),
          child: scrollable
              ? SingleChildScrollView(padding: inner, child: child)
              : Padding(padding: inner, child: child),
        ),
        RibbonTitle(title, color: color),
      ],
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Short windows need the room for the content.
        if (hero != null && MediaQuery.sizeOf(context).height > 560 * s) hero!,
        if (scrollable) Flexible(child: card) else card,
      ],
    );
  }
}

/// A cub looking over the edge of whatever is drawn below it.
class PeekingCub extends StatelessWidget {
  const PeekingCub({super.key, required this.color, required this.mood});

  final Color color;
  final CubMood mood;

  @override
  Widget build(BuildContext context) {
    final s = uiScale(context);
    return SizedBox(
      height: 66 * s,
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: 0,
        maxHeight: 96 * s,
        child: Padding(
          padding: EdgeInsets.only(top: 10 * s),
          child: CubView(size: 76 * s, color: color, mood: mood),
        ),
      ),
    );
  }
}

/// Glossy progress bar in a dark groove.
class ToyProgress extends StatelessWidget {
  const ToyProgress({
    super.key,
    required this.value,
    required this.color,
    required this.height,
    this.width,
    this.onCard = false,
  });

  final double value;
  final Color color;
  final double height;
  final double? width;

  /// On a pop-up card: a light groove, so an empty bar doesn't look full.
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    return Container(
      width: width,
      height: height,
      padding: EdgeInsets.all(height * 0.16),
      decoration: BoxDecoration(
        color: onCard ? Color.lerp(theme.card, theme.textSoft, 0.2) : theme.hud,
        borderRadius: BorderRadius.circular(height),
        border: Border.all(
          color: onCard
              ? Color.lerp(theme.card, theme.textSoft, 0.4)!
              : Colors.white.withValues(alpha: 0.45),
          width: 1,
        ),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: value.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(height),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color.lerp(color, Colors.white, 0.45)!, color],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RibbonPainter extends CustomPainter {
  _RibbonPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, face = h - 8, tail = h * 0.42;
    final side = Paint()..color = shiftColor(color, -0.12);
    final fold = Paint()..color = shiftColor(color, -0.26);
    // Tails behind the face, folded at the inner corners.
    for (final left in const [true, false]) {
      double x(double v) => left ? v : w - v;
      canvas
        ..drawPath(
          Path()
            ..moveTo(x(0), 9)
            ..lineTo(x(tail), 9)
            ..lineTo(x(tail), face)
            ..lineTo(x(tail - 5), h)
            ..lineTo(x(0), h)
            ..lineTo(x(tail * 0.45), 9 + (h - 9) / 2)
            ..close(),
          side,
        )
        ..drawPath(
          Path()
            ..moveTo(x(tail - 5), face - 4)
            ..lineTo(x(tail + 12), face - 4)
            ..lineTo(x(tail + 12), face + 3)
            ..lineTo(x(tail - 5), h)
            ..close(),
          fold,
        );
    }
    final r = RRect.fromLTRBR(
      tail - 5,
      0,
      w - tail + 5,
      face,
      const Radius.circular(12),
    );
    canvas
      ..drawRRect(
        r.shift(const Offset(0, 4)),
        Paint()..color = shiftColor(color, -0.2),
      )
      ..drawRRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [shiftColor(color, 0.1), color],
          ).createShader(r.outerRect),
      )
      ..drawRRect(
        r.deflate(4),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = Colors.white.withValues(alpha: 0.35),
      );
  }

  @override
  bool shouldRepaint(_RibbonPainter old) => old.color != color;
}

/// Chunky toy-like button with a dark outline and a coloured base, tap
/// sound and haptic. Pressing pushes the face down onto the lip.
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

  /// Secondary style: light face with coloured text.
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
    final fg = secondary ? readableOn(color, theme.card) : Colors.white;
    final height = (widget.large ? 58.0 : 46.0) * s;
    final lip = (widget.large ? 6.0 : 5.0) * s;
    final radius = BorderRadius.circular(height * 0.36);
    final edge = secondary
        ? shiftColor(color, theme.dark ? -0.3 : -0.08)
        : shiftColor(color, -0.34);

    final faceTop = secondary
        ? (theme.dark ? shiftColor(theme.card, 0.06) : Colors.white)
        : shiftColor(color, 0.12);
    final faceBottom = secondary ? theme.card : color;
    final lipColor = secondary
        ? Color.lerp(color, theme.card, 0.45)!
        : shiftColor(color, -0.15);

    final face = Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: 22 * s),
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [faceTop, faceBottom],
        ),
        border: Border.all(color: edge, width: 2 * s),
      ),
      // A bright band across the upper half, like a glazed toy.
      foregroundDecoration: BoxDecoration(
        borderRadius: radius,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.08, 0.46, 0.47],
          colors: [
            Colors.white.withValues(alpha: secondary ? 0 : 0.34),
            Colors.white.withValues(alpha: secondary ? 0 : 0.1),
            Colors.white.withValues(alpha: 0),
          ],
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (widget.picture case final picture?) ...[
            GameIconView(picture, size: (widget.large ? 32 : 26) * s),
            SizedBox(width: 7 * s),
          ] else if (widget.icon != null) ...[
            Icon(
              widget.icon,
              color: fg,
              size: (widget.large ? 30 : 23) * s,
              shadows: secondary ? null : gameText(24 * s, ink: edge).shadows,
            ),
            SizedBox(width: 8 * s),
          ],
          // Long (e.g. translated) labels shrink to fit instead of being cut.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                widget.label,
                maxLines: 1,
                style: secondary
                    ? TextStyle(
                        color: fg,
                        fontSize: (widget.large ? 22 : 17) * s,
                        fontWeight: FontWeight.w700,
                      )
                    : gameText((widget.large ? 24 : 18) * s, ink: edge),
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
          opacity: enabled ? 1 : 0.5,
          duration: const Duration(milliseconds: 150),
          child: Stack(
            // The face gets the same width constraints as the button, so a
            // full-width button has a full-width face.
            fit: StackFit.passthrough,
            children: [
              // The lip: the darker "side" of the button, visible below the face.
              Positioned.fill(
                top: lip,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: lipColor,
                    borderRadius: radius,
                    border: Border.all(color: edge, width: 2 * s),
                    boxShadow: _down ? null : liftShadow(edge, strength: 0.7),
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

/// Dark see-through capsule for numbers on top of a scene.
class HudPill extends StatelessWidget {
  const HudPill({super.key, required this.icon, required this.child});

  final GameIcon icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      height: 34 * s,
      padding: EdgeInsets.only(left: 4 * s, right: 14 * s),
      decoration: BoxDecoration(
        color: theme.hud,
        borderRadius: BorderRadius.circular(17 * s),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameIconView(icon, size: 26 * s),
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
    final coins = AppScope.of(context).profile.coins;
    final s = uiScale(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: coins.toDouble()),
      duration: const Duration(milliseconds: 600),
      builder: (context, v, _) => HudPill(
        icon: GameIcon.coin,
        child: Text(
          '${v.round()}',
          style: TextStyle(
            fontSize: 17 * s,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

/// Card with a thick light rim and a tinted base, like a game token.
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
      decoration: panelDecoration(theme, s, alpha: solid ? 1 : 0.93),
      child: child,
    );
  }
}

BoxDecoration panelDecoration(GameTheme theme, double s, {double alpha = 1}) =>
    BoxDecoration(
      color: theme.card.withValues(alpha: alpha),
      borderRadius: BorderRadius.circular(24 * s),
      border: Border.all(
        color: theme.dark
            ? shiftColor(theme.card, 0.14)
            : Color.lerp(theme.accent, Colors.white, 0.62)!,
        width: 4 * s,
      ),
      boxShadow: [
        BoxShadow(
          color: Color.lerp(theme.accent, theme.ink, 0.45)!,
          offset: Offset(0, 6 * s),
        ),
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.22),
          blurRadius: 22,
          offset: Offset(0, 14 * s),
        ),
      ],
    );

/// Square toy-like icon button for top bars.
class RoundIconButton extends StatefulWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;

  @override
  State<RoundIconButton> createState() => _RoundIconButtonState();
}

class _RoundIconButtonState extends State<RoundIconButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    final color = widget.color ?? app.theme.ribbon;
    final press = _down ? 3 * s : 0.0;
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
        child: Padding(
          padding: EdgeInsets.only(top: press, bottom: 4 * s - press),
          child: Container(
            width: 42 * s,
            height: 42 * s,
            decoration: ToyDecoration.of(color, s, lip: 4 * s - press),
            child: Icon(widget.icon, size: 25 * s, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

/// The shared look of small coloured tiles: outline, light top, thick base.
abstract final class ToyDecoration {
  static BoxDecoration of(Color color, double s, {double lip = 4}) =>
      BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [shiftColor(color, 0.14), color],
        ),
        borderRadius: BorderRadius.circular(14 * s),
        border: Border.all(color: shiftColor(color, -0.28), width: 2 * s),
        boxShadow: [
          BoxShadow(color: shiftColor(color, -0.28), offset: Offset(0, lip)),
        ],
      );
}
