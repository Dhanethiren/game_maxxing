import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';

/// The game's rounded typeface. Fredoka has no Cyrillic and lacks a few
/// Turkish letters, so those languages use Nunito for every letter instead of
/// a mix of two fonts. Japanese and Korean fall back to the phone's own font.
abstract final class GameFont {
  static List<Locale>? _phone;
  static String _family = 'Fredoka';

  /// Follows the language the game speaks, which isn't always the phone's
  /// first one.
  static String get family {
    final phone = WidgetsBinding.instance.platformDispatcher.locales;
    if (!identical(phone, _phone)) {
      _phone = phone;
      final spoken = basicLocaleListResolution(phone, L10n.supportedLocales);
      _family = switch (spoken.languageCode) {
        'ru' || 'tr' => 'Nunito',
        _ => 'Fredoka',
      };
    }
    return _family;
  }
}

/// [c] the way the eye sees it (Oklab): lightness 0..1 and two colour axes.
(double, double, double) oklab(Color c) {
  double lin(double v) =>
      v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4).toDouble();
  double root(double v) => pow(max(v, 0), 1 / 3).toDouble();
  final r = lin(c.r), g = lin(c.g), b = lin(c.b);
  final l = root(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
  final m = root(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
  final s = root(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
  return (
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  );
}

/// [c] made lighter or darker by [light] (-1..1) and more or less colourful
/// by [chroma], as the eye sees it: a darker yellow stays a warm yellow and
/// all colours change by the same visible amount.
Color tone(Color c, double light, [double chroma = 1]) {
  var (l, a, b) = oklab(c);
  l = (l + light).clamp(0.0, 1.0);
  a *= chroma;
  b *= chroma;
  double cube(double v) => v * v * v;
  final l2 = cube(l + 0.3963377774 * a + 0.2158037573 * b);
  final m2 = cube(l - 0.1055613458 * a - 0.0638541728 * b);
  final s2 = cube(l - 0.0894841775 * a - 1.2914855480 * b);
  double out(double v) =>
      (v <= 0.0031308
              ? 12.92 * max(v, 0)
              : 1.055 * pow(v, 1 / 2.4).toDouble() - 0.055)
          .clamp(0.0, 1.0);
  return Color.from(
    alpha: c.a,
    red: out(4.0767416621 * l2 - 3.3077115913 * m2 + 0.2309699292 * s2),
    green: out(-1.2684380046 * l2 + 2.6097574011 * m2 - 0.3413193965 * s2),
    blue: out(-0.0041960863 * l2 - 0.7034186147 * m2 + 1.7076147010 * s2),
  );
}

/// A colour theme for the whole game. Themes are the main thing players
/// unlock with coins (a long-term goal that keeps them coming back).
///
/// The block colours share one lightness and strength, so no block shouts
/// louder than the others and the board stays easy on the eyes.
class GameTheme {
  const GameTheme({
    required this.id,
    required this.name,
    required this.price,
    required this.backgroundTop,
    required this.backgroundBottom,
    required this.board,
    required this.emptyCell,
    required this.text,
    required this.textSoft,
    required this.accent,
    required this.blocks,
    this.dark = false,
  });

  final String id;
  final String name;
  final int price;
  final Color backgroundTop;
  final Color backgroundBottom;

  /// The tray that holds the cells, and an empty cell.
  final Color board;
  final Color emptyCell;
  final Color text;
  final Color textSoft;

  /// The main buttons and everything that is selected.
  final Color accent;
  final List<Color> blocks;
  final bool dark;

  /// Face of the main button; white lettering reads well on it.
  Color get action => dark ? const Color(0xFF7863D6) : accent;

  /// Surface of cards, pop-ups and quiet buttons.
  Color get card => dark ? const Color(0xFF3B2E68) : Colors.white;

  /// The lower edge of those surfaces.
  Color get cardEdge =>
      dark ? const Color(0xFF251B47) : Color.lerp(Colors.white, accent, 0.26)!;

  /// A gentle tint on a card: a statistic, a prize, a switched-off control.
  Color get tint => Color.lerp(card, accent, dark ? 0.22 : 0.10)!;

  /// Shadows are a deep shade of the theme, never plain grey.
  Color get shade => dark ? const Color(0xFF0E0823) : text;

  /// Veil over the screen behind a pop-up.
  Color get scrim => shade.withValues(alpha: dark ? 0.62 : 0.46);

  /// The picture of this theme's world, behind the menus.
  String scene({required bool wide}) =>
      'assets/art/scene_$id${wide ? '_wide' : ''}.webp';

  BoxDecoration get background => BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [backgroundTop, backgroundBottom],
    ),
  );

  ThemeData toThemeData() => ThemeData(
    fontFamily: GameFont.family,
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    scaffoldBackgroundColor: backgroundTop,
    textTheme:
        (dark
                ? Typography.material2021().white
                : Typography.material2021().black)
            .apply(
              fontFamily: GameFont.family,
              bodyColor: text,
              displayColor: text,
            ),
    dialogTheme: DialogThemeData(backgroundColor: card),
  );

  static GameTheme byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);

  static const all = <GameTheme>[
    GameTheme(
      id: 'dawn',
      name: 'Lavender Dawn',
      price: 0,
      backgroundTop: Color(0xFFE4E4FF),
      backgroundBottom: Color(0xFFF7F0FF),
      board: Color(0xFFFFFFFF),
      emptyCell: Color(0xFFE7E5FA),
      text: Color(0xFF2C2A52),
      textSoft: Color(0xFF5C5A86),
      accent: Color(0xFF6B5BDE),
      blocks: [
        Color(0xFF82B5F5),
        Color(0xFF7BCB98),
        Color(0xFFF0AB7C),
        Color(0xFFED94A5),
        Color(0xFFB19DE9),
        Color(0xFFF0D077),
        Color(0xFF69C6CB),
      ],
    ),
    GameTheme(
      id: 'ocean',
      name: 'Ocean Calm',
      price: 0, // free
      backgroundTop: Color(0xFFD5EFFF),
      backgroundBottom: Color(0xFFEFFAF8),
      board: Color(0xFFFFFFFF),
      emptyCell: Color(0xFFDCEDF8),
      text: Color(0xFF15344E),
      textSoft: Color(0xFF41637E),
      accent: Color(0xFF2476BE),
      blocks: [
        Color(0xFF69AFF0),
        Color(0xFF6BC8A6),
        Color(0xFFF39C8A),
        Color(0xFF97A1EC),
        Color(0xFF9CD091),
        Color(0xFFF1CC7B),
        Color(0xFFD897C9),
      ],
    ),
    GameTheme(
      id: 'forest',
      name: 'Forest Moss',
      price: 500,
      backgroundTop: Color(0xFFE3F3D6),
      backgroundBottom: Color(0xFFFBF6E2),
      board: Color(0xFFFFFFFF),
      emptyCell: Color(0xFFE4EFDA),
      text: Color(0xFF263B26),
      textSoft: Color(0xFF50684C),
      accent: Color(0xFF3B8144),
      blocks: [
        Color(0xFF88C17B),
        Color(0xFFE39870),
        Color(0xFF64BCA9),
        Color(0xFFEECB75),
        Color(0xFFEA939E),
        Color(0xFFBB9CE0),
        Color(0xFF79BFEC),
      ],
    ),
    GameTheme(
      id: 'sunset',
      name: 'Sunset Glow',
      price: 800,
      backgroundTop: Color(0xFFFFE3D3),
      backgroundBottom: Color(0xFFFFF4E8),
      board: Color(0xFFFFFFFF),
      emptyCell: Color(0xFFFBE7DE),
      text: Color(0xFF4B2A33),
      textSoft: Color(0xFF7A5259),
      accent: Color(0xFFBE4F3A),
      blocks: [
        Color(0xFFF2AC6E),
        Color(0xFFEC8679),
        Color(0xFFEED278),
        Color(0xFFE191B7),
        Color(0xFFBE93D8),
        Color(0xFF87A9EF),
        Color(0xFF6BC3B5),
      ],
    ),
    GameTheme(
      id: 'night',
      name: 'Midnight Stars',
      price: 0, // free: a dark option for evening play
      dark: true,
      backgroundTop: Color(0xFF241B45),
      backgroundBottom: Color(0xFF3F2F6B),
      board: Color(0xFF4A3B7D),
      emptyCell: Color(0xFF332860),
      text: Color(0xFFF6F2FF),
      textSoft: Color(0xFFC3B8E2),
      accent: Color(0xFFA995F5),
      blocks: [
        Color(0xFF82BBF6),
        Color(0xFF82CF9D),
        Color(0xFFF3B083),
        Color(0xFFEF9AA9),
        Color(0xFFBDA3EE),
        Color(0xFFF1D382),
        Color(0xFF72CACE),
      ],
    ),
    GameTheme(
      id: 'sakura',
      name: 'Sakura Breeze',
      price: 1500,
      backgroundTop: Color(0xFFFFE6EF),
      backgroundBottom: Color(0xFFF4F8FF),
      board: Color(0xFFFFFFFF),
      emptyCell: Color(0xFFFAE7EE),
      text: Color(0xFF4D2A3E),
      textSoft: Color(0xFF7D566A),
      accent: Color(0xFFC24B7C),
      blocks: [
        Color(0xFFED95AD),
        Color(0xFFEDD081),
        Color(0xFFD380B8),
        Color(0xFFB7A1E9),
        Color(0xFFF4AA84),
        Color(0xFF7BBEF0),
        Color(0xFF86C99D),
      ],
    ),
  ];
}
