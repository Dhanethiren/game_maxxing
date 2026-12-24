import 'piece.dart';

/// What happened in one game, block by block, in three letters each:
///
/// * the block: `a` is the first of [kShapes], `y` the last,
/// * where its top left corner went: one of 64 [places], row by row,
/// * the seconds since the block before: 0 to 9, then a to z for 10 to 35.
///
/// A block that was never placed is written `k..`, and a second chance
/// ([revive]) empties the hand and the fullest rows. Nothing else is needed to
/// play the game again exactly as it was, which is how the blocks and their
/// difficulty can be judged and tuned on real games (docs/DATA.md).
class GameRecord {
  GameRecord([this._text = '']);

  String _text;

  static const places =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_';
  static const revive = '+++';

  /// Three letters per entry. Longer games than this don't exist outside
  /// tests; the rest would only make the saved game heavy.
  static const entry = 3;
  static const maxEntries = 2000;

  /// The letter of a block, `?` for one from another version of the game.
  static String letter(Piece piece) {
    final i = shapeOf(piece);
    return i < 0 ? '?' : String.fromCharCode(97 + i);
  }

  int get entries => _text.length ~/ entry;

  void _add(String three) {
    if (entries < maxEntries) _text += three;
  }

  void placed(Piece piece, int row, int col, Duration thought) => _add(
    letter(piece) +
        places[row * 8 + col] +
        thought.inSeconds.clamp(0, 35).toRadixString(36),
  );

  void revived(Iterable<Piece?> hand) {
    _add(_unplaced(hand));
    _add(revive);
  }

  static String _unplaced(Iterable<Piece?> hand) => [
    for (final p in hand)
      if (p != null) '${letter(p)}..',
  ].join();

  /// The record so far, with the blocks still in the [hand].
  String read(Iterable<Piece?> hand) => _text + _unplaced(hand);

  /// The way it is kept in a saved game.
  String get saved => _text;
}
