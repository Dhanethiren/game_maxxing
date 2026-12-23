import 'package:material_ui/material_ui.dart';

/// A colour theme for the whole game. Themes are the main thing players
/// unlock with coins (a long-term goal that keeps them coming back).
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
  final Color board;
  final Color emptyCell;
  final Color text;
  final Color textSoft;
  final Color accent;
  final List<Color> blocks;
  final bool dark;

  /// Surface colour for cards and dialogs.
  Color get card => dark ? const Color(0xFF40344D) : const Color(0xFFFBFAFF);

  BoxDecoration get background => BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [backgroundTop, backgroundBottom],
    ),
  );

  ThemeData toThemeData() => ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: accent,
      brightness: dark ? Brightness.dark : Brightness.light,
    ),
    scaffoldBackgroundColor: backgroundTop,
    textTheme:
        (dark
                ? Typography.material2021().white
                : Typography.material2021().black)
            .apply(bodyColor: text, displayColor: text),
    dialogTheme: DialogThemeData(backgroundColor: card),
  );

  static GameTheme byId(String id) =>
      all.firstWhere((t) => t.id == id, orElse: () => all.first);

  static const all = <GameTheme>[
    GameTheme(
      id: 'dawn',
      name: 'Lavender Dawn',
      price: 0,
      backgroundTop: Color(0xFFE9E4F7),
      backgroundBottom: Color(0xFFDDF1EC),
      board: Color(0x66FFFFFF),
      emptyCell: Color(0xFFD8D1EA),
      text: Color(0xFF454563),
      textSoft: Color(0xFF606084),
      accent: Color(0xFF7F6BBB),
      blocks: [
        Color(0xFF5FA9E8),
        Color(0xFF6FC088),
        Color(0xFFF5A56D),
        Color(0xFFEA86AE),
        Color(0xFF9C88E6),
        Color(0xFFF2C650),
        Color(0xFF4DBDB4),
      ],
    ),
    GameTheme(
      id: 'ocean',
      name: 'Ocean Calm',
      price: 300,
      backgroundTop: Color(0xFFDFF3FB),
      backgroundBottom: Color(0xFFE6ECFA),
      board: Color(0x55FFFFFF),
      emptyCell: Color(0xFFC6DCEA),
      text: Color(0xFF2F4A63),
      textSoft: Color(0xFF4F6B84),
      accent: Color(0xFF2F7FB8),
      blocks: [
        Color(0xFF479FE0),
        Color(0xFF35BFA6),
        Color(0xFFF4977F),
        Color(0xFF7C8CE0),
        Color(0xFF8ADBC6),
        Color(0xFFF3CB78),
        Color(0xFF2F6FAE),
      ],
    ),
    GameTheme(
      id: 'forest',
      name: 'Forest Moss',
      price: 500,
      backgroundTop: Color(0xFFEAF2E3),
      backgroundBottom: Color(0xFFF4EFE1),
      board: Color(0x55FFFFFF),
      emptyCell: Color(0xFFD5DEC8),
      text: Color(0xFF3E4A3A),
      textSoft: Color(0xFF5F6D57),
      accent: Color(0xFF56874A),
      blocks: [
        Color(0xFF7DB56B),
        Color(0xFFC98B4B),
        Color(0xFF4C8C74),
        Color(0xFFE9BE66),
        Color(0xFFB3CF74),
        Color(0xFFBE6B57),
        Color(0xFF8C7DB6),
      ],
    ),
    GameTheme(
      id: 'sunset',
      name: 'Sunset Glow',
      price: 800,
      backgroundTop: Color(0xFFFDE8D7),
      backgroundBottom: Color(0xFFF9D7E0),
      board: Color(0x55FFFFFF),
      emptyCell: Color(0xFFEACDD5),
      text: Color(0xFF5A3D4A),
      textSoft: Color(0xFF775363),
      accent: Color(0xFFC95A41),
      blocks: [
        Color(0xFFF39A45),
        Color(0xFFE8644F),
        Color(0xFFF9C79A),
        Color(0xFFDB6C93),
        Color(0xFFF6CF5E),
        Color(0xFF9A6BB4),
        Color(0xFF6C7DC4),
      ],
    ),
    GameTheme(
      id: 'night',
      name: 'Midnight Stars',
      price: 0, // free: a dark option for evening play
      dark: true,
      backgroundTop: Color(0xFF2A2233),
      backgroundBottom: Color(0xFF3D2C3F),
      board: Color(0x22FFFFFF),
      emptyCell: Color(0xFF3B3147),
      text: Color(0xFFF3EAF0),
      textSoft: Color(0xFFC3B2C4),
      accent: Color(0xFFD9A8D6),
      // Dusty pastels on warm plum: easy on the eyes at night, and clearly not
      // the neon-on-navy look of other block puzzles.
      blocks: [
        Color(0xFF8FBBD9),
        Color(0xFFA3CB9C),
        Color(0xFFEDAE8C),
        Color(0xFFE59BB4),
        Color(0xFFB9A3DE),
        Color(0xFFEBD596),
        Color(0xFF83C9BE),
      ],
    ),
    GameTheme(
      id: 'sakura',
      name: 'Sakura Breeze',
      price: 1500,
      backgroundTop: Color(0xFFFCEFF3),
      backgroundBottom: Color(0xFFF3F0FA),
      board: Color(0x55FFFFFF),
      emptyCell: Color(0xFFF1D6E0),
      text: Color(0xFF5B4452),
      textSoft: Color(0xFF7A616F),
      accent: Color(0xFFC95A86),
      blocks: [
        Color(0xFFF08BB0),
        Color(0xFFF6DB93),
        Color(0xFFC6588A),
        Color(0xFFB18FE4),
        Color(0xFFF39C74),
        Color(0xFF7DBBE0),
        Color(0xFF94CB9F),
      ],
    ),
  ];
}
