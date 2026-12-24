import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../app/screen_watcher.dart';
import '../l10n/l10n.dart';
import 'art.dart';
import 'game_theme.dart';

export 'art.dart' show GameIcon, GameIconView;

/// WCAG contrast ratio between two opaque colours (1..21).
double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + 0.05) / (min(x, y) + 0.05);
}

/// [color] made darker or lighter until text in it reads well (4.5:1) on
/// [background].
Color readableOn(Color color, Color background) {
  final step = background.computeLuminance() > 0.4 ? -0.02 : 0.02;
  var c = color;
  for (var i = 0; i < 50 && contrast(c, background) < 4.5; i++) {
    c = tone(c, step);
  }
  return c;
}

/// Colours with a fixed meaning in every theme.
abstract final class Signal {
  /// Done, reached, on its way there.
  static const good = Color(0xFF45B386);

  /// Watch an ad for a reward: always this warm yellow, and only this.
  static const reward = Color(0xFFF7C75B);
  static const rewardEdge = Color(0xFFD99A35);
  static const rewardInk = Color(0xFF4B3310);

  /// "Something is waiting here" dots.
  static const badge = Color(0xFFEE6A7C);
}

/// Soft, wide shadow under cards and buttons, in a deep shade of the theme.
List<BoxShadow> liftShadow(GameTheme theme, {double strength = 1}) => [
  BoxShadow(
    color: theme.shade.withValues(alpha: (theme.dark ? 0.5 : 0.13) * strength),
    blurRadius: 18 * strength,
    offset: Offset(0, 7 * strength),
  ),
];

/// The text of a pop-up.
Widget bodyText(BuildContext context, String text) => Text(
  text,
  textAlign: TextAlign.center,
  style: TextStyle(
    fontSize: 16 * uiScale(context),
    color: AppScope.of(context).theme.textSoft,
    height: 1.35,
  ),
);

/// The world of the current theme behind the menus. [quiet] leaves only its
/// colours, so nothing behind the board asks for attention.
class ThemedBackground extends StatelessWidget {
  const ThemedBackground({super.key, required this.child, this.quiet = false});

  final Widget child;
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final size = MediaQuery.sizeOf(context);
    return DecoratedBox(
      decoration: theme.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (!quiet)
            Image.asset(
              theme.scene(wide: size.width > size.height),
              fit: BoxFit.cover,
              alignment: Alignment.bottomCenter,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
              frameBuilder: (_, child, frame, sync) => AnimatedOpacity(
                opacity: frame == null ? 0 : 1,
                duration: Duration(milliseconds: sync ? 0 : 260),
                child: child,
              ),
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          child,
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------- pressing

/// The one thing every button in the game is made of: a smooth cap on a
/// slightly deeper base, built like the blocks. It sinks onto its base under
/// the finger and springs back.
class PressCap extends StatefulWidget {
  const PressCap({
    super.key,
    required this.child,
    required this.onPressed,
    required this.face,
    required this.edge,
    required this.radius,
    required this.lip,
    this.label,
    this.lit = true,
  });

  final Widget child;

  /// Null = nothing happens and it lies flat.
  final VoidCallback? onPressed;
  final Color face;
  final Color edge;
  final double radius;

  /// How far the cap stands above the base.
  final double lip;

  /// What screen readers say.
  final String? label;

  /// With a shadow and light on its rim.
  final bool lit;

  @override
  State<PressCap> createState() => _PressCapState();
}

class _PressCapState extends State<PressCap> {
  bool _down = false;
  DateTime _since = DateTime(0);
  Timer? _release;

  /// Even the quickest tap shows the whole movement.
  static const _shortest = Duration(milliseconds: 90);

  void _press() {
    _release?.cancel();
    _since = DateTime.now();
    setState(() => _down = true);
  }

  void _lift() {
    final left = _shortest - DateTime.now().difference(_since);
    _release?.cancel();
    if (left <= Duration.zero) {
      setState(() => _down = false);
    } else {
      _release = Timer(left, () {
        if (mounted) setState(() => _down = false);
      });
    }
  }

  @override
  void dispose() {
    _release?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final enabled = widget.onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.label != null && enabled ? widget.onPressed : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: enabled ? (_) => _press() : null,
        onTapCancel: enabled ? _lift : null,
        onTapUp: enabled ? (_) => _lift() : null,
        onTap: enabled
            ? () {
                app.tap();
                widget.onPressed!();
              }
            : null,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: _down || !enabled ? 1 : 0),
          duration: Duration(milliseconds: _down ? 55 : 260),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          builder: (context, v, child) => CustomPaint(
            painter: _CapPainter(
              face: widget.face,
              edge: widget.edge,
              radius: widget.radius,
              lip: widget.lip,
              sink: v,
              shade: widget.lit && enabled ? app.theme.shade : null,
              dark: app.theme.dark,
            ),
            child: Transform.translate(
              offset: Offset(0, widget.lip * 0.85 * v),
              child: child,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.only(bottom: widget.lip),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _CapPainter extends CustomPainter {
  const _CapPainter({
    required this.face,
    required this.edge,
    required this.radius,
    required this.lip,
    required this.sink,
    required this.shade,
    required this.dark,
  });

  final Color face;
  final Color edge;
  final double radius;
  final double lip;

  /// 0 = up, 1 = pressed down. A little below 0 while it springs back.
  final double sink;
  final Color? shade;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Radius.circular(min(radius, (size.height - lip) / 2));
    final down = lip * 0.85 * sink;
    final base = RRect.fromLTRBR(0, max(down, 0), size.width, size.height, r);
    if (shade case final shade?) {
      canvas.drawRRect(
        base.shift(Offset(0, lip * 1.1 * (1 - sink * 0.8))),
        Paint()
          ..color = Color.lerp(shade, edge, 0.45)!.withValues(
            alpha: (dark ? 0.5 : 0.24) * (1 - sink * 0.5).clamp(0.0, 1.0),
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, lip * 1.7),
      );
    }
    final cap = RRect.fromLTRBR(
      0,
      down,
      size.width,
      size.height - lip + down,
      r,
    );
    final top = tone(face, 0.035, 0.94);
    canvas
      ..drawRRect(base, Paint()..color = edge)
      ..drawRRect(
        cap,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, face],
          ).createShader(cap.outerRect),
      );
    if (shade != null) {
      // Light on the upper rim, as on the blocks.
      canvas.drawRRect(
        cap.deflate(0.9),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: const [0, 0.42],
            colors: [
              Colors.white.withValues(alpha: dark ? 0.28 : 0.5),
              Colors.white.withValues(alpha: 0),
            ],
          ).createShader(cap.outerRect),
      );
    }
  }

  @override
  bool shouldRepaint(_CapPainter old) =>
      old.sink != sink ||
      old.face != face ||
      old.edge != edge ||
      old.radius != radius ||
      old.lip != lip ||
      old.shade != shade;
}

/// What a button means, which decides how it looks. A screen has one primary
/// button; everything else steps back.
enum ButtonKind {
  /// The one main action, in the theme's colour.
  primary,

  /// Other actions: white, with coloured lettering.
  secondary,

  /// Watch an ad for a reward: warm yellow, with the film sign.
  reward,
}

/// Button with a label and, if given, an icon.
class SoftButton extends StatelessWidget {
  const SoftButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.picture,
    this.kind = ButtonKind.primary,
    this.large = false,
    this.minWidth = 0,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// One of the game's own pictures instead of [icon].
  final GameIcon? picture;
  final ButtonKind kind;

  /// The big buttons of a screen: the icon sits in a round badge at the
  /// start, the label in the middle.
  final bool large;

  /// Smallest width on a 390dp phone (scales with the screen).
  final double minWidth;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final enabled = onPressed != null;
    final (face, edge, ink) = switch (kind) {
      _ when !enabled => (
        Color.lerp(theme.card, theme.textSoft, theme.dark ? 0.16 : 0.13)!,
        Color.lerp(theme.card, theme.textSoft, theme.dark ? 0.06 : 0.24)!,
        Color.lerp(theme.card, theme.textSoft, 0.82)!,
      ),
      ButtonKind.primary => (
        theme.action,
        tone(theme.action, -0.12, 1.05),
        Colors.white,
      ),
      ButtonKind.secondary => (
        theme.card,
        theme.cardEdge,
        readableOn(theme.accent, theme.card),
      ),
      ButtonKind.reward => (Signal.reward, Signal.rewardEdge, Signal.rewardInk),
    };
    final height = (large ? 60.0 : 50.0) * s;
    final picture =
        this.picture ?? (kind == ButtonKind.reward ? GameIcon.video : null);
    final glyph = (large ? 40.0 : 27.0) * s;
    final Widget? mark = picture != null
        ? Opacity(
            opacity: enabled ? 1 : 0.45,
            child: GameIconView(picture, size: large ? glyph * 0.92 : glyph),
          )
        : icon == null
        ? null
        : large
        ? Container(
            width: glyph,
            height: glyph,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ink.withValues(
                alpha: kind == ButtonKind.primary && enabled ? 0.2 : 0.1,
              ),
            ),
            child: Icon(icon, color: ink, size: 27 * s),
          )
        : Icon(icon, color: ink, size: 24 * s);

    // Long (e.g. translated) labels shrink to fit instead of being cut.
    final text = FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        label,
        maxLines: 1,
        style: TextStyle(
          color: ink,
          fontSize: (large ? 22 : 17.5) * s,
          height: 1.15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    return PressCap(
      label: label,
      onPressed: onPressed,
      face: face,
      edge: edge,
      radius: height * 0.36,
      lip: (large ? 5 : 4) * s,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: minWidth * s,
          minHeight: height,
          maxHeight: height,
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: (large ? 10 : 18) * s),
          child: large && mark != null
              ? CustomMultiChildLayout(
                  delegate: _MarkAndLabel(6 * s),
                  children: [
                    LayoutId(id: 'mark', child: mark),
                    LayoutId(id: 'label', child: text),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (mark != null) ...[mark, SizedBox(width: 8 * s)],
                    Flexible(child: text),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The mark at the start, the label in the middle of the button. A label too
/// long for that takes the free room at the end before it shrinks.
class _MarkAndLabel extends MultiChildLayoutDelegate {
  _MarkAndLabel(this.gap);
  final double gap;

  @override
  void performLayout(Size size) {
    final mark = layoutChild('mark', BoxConstraints.loose(size));
    final start = mark.width + gap;
    final label = layoutChild(
      'label',
      BoxConstraints(
        maxWidth: max(0, size.width - start - gap),
        maxHeight: size.height,
      ),
    );
    positionChild('mark', Offset(0, (size.height - mark.height) / 2));
    positionChild(
      'label',
      Offset(
        max(start, (size.width - label.width) / 2),
        (size.height - label.height) / 2,
      ),
    );
  }

  @override
  bool shouldRelayout(_MarkAndLabel old) => old.gap != gap;
}

/// The quietest action ("No thanks", "Close"): only words, but easy to read
/// and to hit.
class QuietButton extends StatelessWidget {
  const QuietButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.picture,
    this.color,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// A white picture instead of [icon]. It takes the colour of the text.
  final GameIcon? picture;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    final ink = color ?? app.theme.textSoft;
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: ink,
        minimumSize: Size(64 * s, 46 * s),
        padding: EdgeInsets.symmetric(horizontal: 18 * s),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16 * s),
        ),
      ),
      onPressed: onPressed == null
          ? null
          : () {
              app.tap();
              onPressed!();
            },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (picture case final picture?) ...[
            ColorFiltered(
              colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
              child: GameIconView(picture, size: 24 * s),
            ),
            SizedBox(width: 8 * s),
          ] else if (icon != null) ...[
            Icon(icon, size: 21 * s, color: ink),
            SizedBox(width: 8 * s),
          ],
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: GameFont.family,
                fontSize: 16 * s,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Square icon button for top bars.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.label,
  });

  final IconData icon;
  final VoidCallback? onPressed;

  /// What screen readers say.
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    // No Tooltip around it: that takes over every press longer than half a
    // second, and then the button does nothing. Screen readers get the label.
    return PressCap(
      label: label,
      onPressed: onPressed,
      face: theme.card,
      edge: theme.cardEdge,
      radius: 16 * s,
      lip: 3.5 * s,
      child: SizedBox.square(
        dimension: 46 * s,
        child: Icon(
          icon,
          size: 26 * s,
          color: readableOn(theme.accent, theme.card),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------- surfaces

/// Light surface for things that float over a scene but can't be pressed.
BoxDecoration floatingDecoration(GameTheme theme, double radius) =>
    BoxDecoration(
      color: theme.card,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: liftShadow(theme, strength: 0.8),
    );

/// A screen's title.
class TitlePill extends StatelessWidget {
  const TitlePill(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      height: 42 * s,
      padding: EdgeInsets.symmetric(horizontal: 20 * s),
      decoration: floatingDecoration(theme, 21 * s),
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

/// Capsule for a number, with its picture at the start.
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
      padding: EdgeInsets.only(left: 5 * s, right: 14 * s),
      decoration: floatingDecoration(theme, 19 * s),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GameIconView(icon, size: 28 * s),
          SizedBox(width: 7 * s),
          child,
        ],
      ),
    );
  }
}

/// A number that counts up to [value] and slows down softly at the end. The
/// room for each digit follows in a glide: digits differ in width, so in plain
/// text a "1" that comes and goes makes the whole number shake.
class CountUp extends StatelessWidget {
  const CountUp(
    this.value, {
    super.key,
    required this.style,
    this.from,
    this.time = const Duration(milliseconds: 450),
  });

  final int value;
  final TextStyle style;

  /// Where the first count starts; otherwise [value] is just there.
  final int? from;
  final Duration time;

  @override
  Widget build(BuildContext context) {
    final look = DefaultTextStyle.of(context).style.merge(style);
    final widths = [
      for (var digit = 0; digit < 10; digit++)
        TextPainter.computeWidth(
          text: TextSpan(text: '$digit', style: look),
          textDirection: TextDirection.ltr,
          textScaler: MediaQuery.textScalerOf(context),
        ),
    ];
    int? places; // digits of the number shown first
    return Semantics(
      label: '$value',
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: from?.toDouble(), end: value.toDouble()),
        duration: time,
        curve: Curves.easeOutCubic,
        builder: (context, v, _) {
          final number = '${v.round()}';
          places ??= number.length;
          return Row(
            mainAxisSize: MainAxisSize.min,
            textDirection: TextDirection.ltr,
            children: [
              for (final (i, digit) in number.split('').indexed)
                TweenAnimationBuilder<double>(
                  key: ValueKey(number.length - i),
                  tween: Tween(
                    // A new digit in front makes its room as it comes.
                    begin: number.length - i > places! ? 0 : null,
                    end: widths[int.parse(digit)],
                  ),
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutCubic,
                  builder: (context, width, child) => Align(
                    widthFactor: width / widths[int.parse(digit)],
                    heightFactor: 1,
                    child: child,
                  ),
                  child: Text(digit, style: style),
                ),
            ],
          );
        },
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
    return HudPill(
      icon: GameIcon.coin,
      child: CountUp(
        app.profile.coins,
        time: const Duration(milliseconds: 600),
        style: TextStyle(
          fontSize: 17 * s,
          fontWeight: FontWeight.w700,
          color: app.theme.text,
        ),
      ),
    );
  }
}

/// For a window that opens by itself: it takes no touches for its first half
/// second. A finger that is still playing must not press a button that appears
/// under it, least of all one that starts an ad.
class SettlesFirst extends StatelessWidget {
  const SettlesFirst({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 500),
    builder: (_, t, child) => AbsorbPointer(absorbing: t < 1, child: child),
    child: child,
  );
}

/// Shows [builder]'s pop-up over a soft veil. It rises a little as it fades in
/// and settles without a wobble. [name] is what the statistics call it. One the
/// player hasn't asked for opens [byItself] and lets their finger finish first.
Future<T?> showSoftDialog<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool dismissible = true,
  bool byItself = false,
  required String name,
}) => showGeneralDialog<T>(
  context: context,
  routeSettings: ScreenName(name),
  barrierDismissible: dismissible,
  barrierLabel: context.l10n.close,
  barrierColor: AppScope.read(context).theme.scrim,
  transitionDuration: const Duration(milliseconds: 280),
  pageBuilder: (context, _, _) =>
      byItself ? SettlesFirst(child: builder(context)) : builder(context),
  transitionBuilder: (context, anim, _, child) {
    final t = CurvedAnimation(
      parent: anim,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeIn,
    );
    return FadeTransition(
      opacity: t,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.035),
          end: Offset.zero,
        ).animate(t),
        child: ScaleTransition(
          scale: Tween(begin: 0.94, end: 1.0).animate(t),
          child: child,
        ),
      ),
    );
  },
);

/// Where a pop-up sits: in the middle, as wide as is comfortable. In a window
/// that is too short for it the whole card gets a little smaller (down to
/// [smallest]), so that no button hides below the edge. What still doesn't fit
/// scrolls inside it.
class PopupRoom extends StatelessWidget {
  const PopupRoom({super.key, required this.child, this.smallest = 0.6});
  final Widget child;
  final double smallest;

  @override
  Widget build(BuildContext context) {
    final s = uiScale(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.all(20 * s),
        child: LayoutBuilder(
          builder: (context, room) => Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: min(344 * s, room.maxWidth),
                  maxHeight: room.maxHeight / smallest,
                ),
                child: child,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A pop-up's card with its title, picture and buttons.
class DialogFrame extends StatelessWidget {
  const DialogFrame({
    super.key,
    required this.title,
    required this.children,
    this.picture,
    this.footer,
  });

  final String title;
  final GameIcon? picture;
  final List<Widget> children;

  /// For a long list: a button that stays in place while the list scrolls.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return PopupRoom(
      smallest: footer == null ? 0.6 : 1,
      child: Material(
        color: Colors.transparent,
        child: PopCard(
          title: title,
          picture: picture,
          footer: footer,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Buttons share one comfortable width.
              for (final child in children)
                child is SoftButton
                    ? SizedBox(width: double.infinity, child: child)
                    : child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Pop-up card: one clean surface with a deeper lower edge. A picture, if
/// given, sits on its upper edge.
class PopCard extends StatelessWidget {
  const PopCard({
    super.key,
    required this.title,
    required this.child,
    this.picture,
    this.footer,
  });

  final String title;
  final Widget child;
  final GameIcon? picture;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    // Short windows need the room for the content.
    final picture = MediaQuery.sizeOf(context).height > 560 * s
        ? this.picture
        : null;
    final inner = EdgeInsets.fromLTRB(
      22 * s,
      14 * s,
      22 * s,
      footer == null ? 24 * s : 0,
    );
    final disc = 100 * s, sticksOut = 50 * s;

    final card = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.cardEdge,
        borderRadius: BorderRadius.circular(30 * s),
        boxShadow: [
          BoxShadow(
            color: theme.shade.withValues(alpha: 0.32),
            blurRadius: 36 * s,
            offset: Offset(0, 16 * s),
          ),
        ],
      ),
      padding: EdgeInsets.only(bottom: 6 * s),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: theme.card,
          borderRadius: BorderRadius.circular(30 * s),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: picture == null ? 24 * s : disc - sticksOut + 4 * s,
            ),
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
            Flexible(
              child: SingleChildScrollView(padding: inner, child: child),
            ),
            if (footer case final footer?)
              Padding(
                padding: EdgeInsets.fromLTRB(22 * s, 12 * s, 22 * s, 20 * s),
                child: SizedBox(width: double.infinity, child: footer),
              ),
          ],
        ),
      ),
    );
    if (picture == null) return card;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Padding(
          padding: EdgeInsets.only(top: sticksOut),
          child: card,
        ),
        Container(
          width: disc,
          height: disc,
          decoration: BoxDecoration(color: theme.card, shape: BoxShape.circle),
          alignment: Alignment.center,
          // It lands on the card just after the card itself.
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 520),
            curve: const Interval(0.3, 1, curve: Curves.easeOutBack),
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: GameIconView(picture, size: 78 * s),
          ),
        ),
      ],
    );
  }
}

/// Card on top of a scene.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      width: double.infinity,
      padding: padding ?? EdgeInsets.all(16 * s),
      decoration: floatingDecoration(theme, 24 * s),
      child: child,
    );
  }
}

/// Small tinted box inside a card: a statistic, a prize, a day.
class TintBox extends StatelessWidget {
  const TintBox({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Container(
      padding:
          padding ?? EdgeInsets.symmetric(horizontal: 13 * s, vertical: 7 * s),
      decoration: BoxDecoration(
        color: theme.tint,
        borderRadius: BorderRadius.circular(14 * s),
      ),
      child: child,
    );
  }
}

/// Progress bar in a soft groove.
class SoftProgress extends StatelessWidget {
  const SoftProgress({
    super.key,
    required this.value,
    required this.height,
    this.color = Signal.good,
    this.width,
  });

  final double value;
  final Color color;
  final double height;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final share = value.clamp(0.0, 1.0);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: Color.lerp(theme.card, theme.text, 0.13),
        borderRadius: BorderRadius.circular(height),
      ),
      alignment: Alignment.centerLeft,
      child: share == 0
          ? null
          : LayoutBuilder(
              builder: (context, box) => Container(
                // Never narrower than its round ends.
                width: max(height, box.maxWidth * share),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(height),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [tone(color, 0.05), color],
                  ),
                ),
              ),
            ),
    );
  }
}
