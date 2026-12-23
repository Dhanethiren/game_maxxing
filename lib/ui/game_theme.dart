import 'package:material_ui/material_ui.dart';

/// The game's rounded typeface. Fredoka has no Cyrillic and lacks a few
/// Turkish letters, so those languages use Nunito for every letter instead of
/// a mix of two fonts. Japanese and Korean fall back to the phone's own font.
abstract final class GameFont {
  static String get family =>
      switch (WidgetsBinding.instance.platformDispatcher.locale.languageCode) {
        'ru' || 'tr' => 'Nunito',
        _ => 'Fredoka',
      };
}

/// The painted world behind each theme (see scenery.dart).
enum Scene { islands, ocean, forest, sunset, night, blossom }

/// A colour theme for the whole game. Themes are the main thing players
/// unlock with coins (a long-term goal that keeps them coming back).
class GameTheme {
  const GameTheme({
    required this.id,
    required this.name,
    required this.price,
    required this.scene,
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
  final Scene scene;
  final Color backgroundTop;
  final Color backgroundBottom;

  /// The tray the cells are pressed into, and an empty cell.
  final Color board;
  final Color emptyCell;
  final Color text;
  final Color textSoft;
  final Color accent;
  final List<Color> blocks;
  final bool dark;

  /// Surface colour for cards and dialogs.
  Color get card => dark ? const Color(0xFF43345A) : const Color(0xFFFFFBF4);

  /// Dark outline for big white lettering and chunky shapes.
  Color get ink => dark ? const Color(0xFF1C1230) : text;

  /// Ribbons and icon buttons.
  Color get ribbon => dark ? const Color(0xFF8E5BD0) : accent;

  /// Capsules behind numbers in top bars.
  Color get hud => Color.lerp(ink, accent, 0.18)!.withValues(alpha: 0.72);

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
      scene: Scene.islands,
      backgroundTop: Color(0xFFC3B2FF),
      backgroundBottom: Color(0xFFFFDDF0),
      board: Color(0xFFA892EE),
      emptyCell: Color(0xFFD3C5FF),
      text: Color(0xFF2B1A5C),
      textSoft: Color(0xFF4B3A80),
      accent: Color(0xFF7A45E6),
      blocks: [
        Color(0xFF3FA9F5),
        Color(0xFF43C463),
        Color(0xFFFF9330),
        Color(0xFFFF6B9F),
        Color(0xFF9259F0),
        Color(0xFFFFC928),
        Color(0xFF1FC4B2),
      ],
    ),
    GameTheme(
      id: 'ocean',
      name: 'Ocean Calm',
      price: 0, // free
      scene: Scene.ocean,
      backgroundTop: Color(0xFF9BE3FF),
      backgroundBottom: Color(0xFFD8FBF3),
      board: Color(0xFF5FB9E6),
      emptyCell: Color(0xFFB4E4F8),
      text: Color(0xFF0C3554),
      textSoft: Color(0xFF28587C),
      accent: Color(0xFF1272C4),
      blocks: [
        Color(0xFF2A86E8),
        Color(0xFF14B88F),
        Color(0xFFFF7F62),
        Color(0xFF6D6BEB),
        Color(0xFF7EDD74),
        Color(0xFFFFC83D),
        Color(0xFFD65FB8),
      ],
    ),
    GameTheme(
      id: 'forest',
      name: 'Forest Moss',
      price: 500,
      scene: Scene.forest,
      backgroundTop: Color(0xFFC9F0B0),
      backgroundBottom: Color(0xFFFFF3CF),
      board: Color(0xFF86BE6C),
      emptyCell: Color(0xFFCDE8B4),
      text: Color(0xFF1F3B1C),
      textSoft: Color(0xFF40603A),
      accent: Color(0xFF3E8E32),
      blocks: [
        Color(0xFF5FBF3F),
        Color(0xFFE0792B),
        Color(0xFF1F9C86),
        Color(0xFFFFC42E),
        Color(0xFFE8547A),
        Color(0xFF8E6BE0),
        Color(0xFF3E9BE0),
      ],
    ),
    GameTheme(
      id: 'sunset',
      name: 'Sunset Glow',
      price: 800,
      scene: Scene.sunset,
      backgroundTop: Color(0xFFFFC59A),
      backgroundBottom: Color(0xFFFFD9E4),
      board: Color(0xFFE88E86),
      emptyCell: Color(0xFFFBCDBF),
      text: Color(0xFF4F1D36),
      textSoft: Color(0xFF783F55),
      accent: Color(0xFFD2432F),
      blocks: [
        Color(0xFFFF9A1F),
        Color(0xFFEE4B3C),
        Color(0xFFFFD23C),
        Color(0xFFE0559E),
        Color(0xFF8F52C9),
        Color(0xFF4C7BE0),
        Color(0xFF2FB59E),
      ],
    ),
    GameTheme(
      id: 'night',
      name: 'Midnight Stars',
      price: 0, // free: a dark option for evening play
      scene: Scene.night,
      dark: true,
      backgroundTop: Color(0xFF2B2044),
      backgroundBottom: Color(0xFF4B3260),
      board: Color(0xFF2C2143),
      emptyCell: Color(0xFF43355F),
      text: Color(0xFFFAF1FF),
      textSoft: Color(0xFFCDBADC),
      accent: Color(0xFFD59BF5),
      blocks: [
        Color(0xFF6FB6F2),
        Color(0xFF7FD08A),
        Color(0xFFFFA66B),
        Color(0xFFFF8AB0),
        Color(0xFFB08CFF),
        Color(0xFFFFD773),
        Color(0xFF58D0C4),
      ],
    ),
    GameTheme(
      id: 'sakura',
      name: 'Sakura Breeze',
      price: 1500,
      scene: Scene.blossom,
      backgroundTop: Color(0xFFFFD3E2),
      backgroundBottom: Color(0xFFE9F6FF),
      board: Color(0xFFF0A3BF),
      emptyCell: Color(0xFFFCDCE7),
      text: Color(0xFF56203C),
      textSoft: Color(0xFF814863),
      accent: Color(0xFFD43B78),
      blocks: [
        Color(0xFFFF6FA5),
        Color(0xFFFFCB3D),
        Color(0xFFC23E86),
        Color(0xFF9A6BF0),
        Color(0xFFFF8E4F),
        Color(0xFF4FA9EE),
        Color(0xFF55BF7C),
      ],
    ),
  ];
}
