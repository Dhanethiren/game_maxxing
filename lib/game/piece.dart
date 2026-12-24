import 'dart:math';

import 'package:flutter/foundation.dart';

/// A cell offset inside a piece, relative to the piece's top-left corner.
@immutable
class Cell {
  const Cell(this.row, this.col);
  final int row;
  final int col;

  @override
  bool operator ==(Object other) =>
      other is Cell && other.row == row && other.col == col;

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => '($row,$col)';
}

/// A block shape the player drags onto the board.
@immutable
class Piece {
  const Piece(this.cells, this.colorIndex);

  final List<Cell> cells;

  /// Index into the theme's block colours (GameTheme.blocks).
  final int colorIndex;

  int get rows => cells.map((c) => c.row).reduce(max) + 1;
  int get cols => cells.map((c) => c.col).reduce(max) + 1;
  int get size => cells.length;

  Map<String, dynamic> toJson() => {
    'c': [
      for (final c in cells) [c.row, c.col],
    ],
    'k': colorIndex,
  };

  static Piece fromJson(Map<String, dynamic> json) => Piece([
    for (final c in json['c'] as List) Cell((c as List)[0] as int, c[1] as int),
  ], json['k'] as int);
}

/// Builds a shape from an ASCII drawing, e.g. `['##', '#.']`.
List<Cell> _shape(List<String> rows) => [
  for (var r = 0; r < rows.length; r++)
    for (var c = 0; c < rows[r].length; c++)
      if (rows[r][c] == '#') Cell(r, c),
];

/// Every shape the game can deal, with a relative weight.
///
/// Small shapes are a little more common so the board rarely feels hopeless.
/// The dealer shifts these weights with the difficulty (see Dealer.piece).
final List<(List<Cell>, int)> kShapes = [
  (_shape(['#']), 3),
  (_shape(['##']), 4),
  (_shape(['#', '#']), 4),
  (_shape(['###']), 4),
  (_shape(['#', '#', '#']), 4),
  (_shape(['####']), 2),
  (_shape(['#', '#', '#', '#']), 2),
  (_shape(['#####']), 1),
  (_shape(['#', '#', '#', '#', '#']), 1),
  (_shape(['##', '##']), 4),
  (_shape(['###', '###', '###']), 1),
  (_shape(['##', '#.']), 3),
  (_shape(['##', '.#']), 3),
  (_shape(['#.', '##']), 3),
  (_shape(['.#', '##']), 3),
  (_shape(['#..', '###']), 2),
  (_shape(['..#', '###']), 2),
  (_shape(['###', '#..']), 2),
  (_shape(['###', '..#']), 2),
  (_shape(['#.', '#.', '##']), 2),
  (_shape(['.#', '.#', '##']), 2),
  (_shape(['###', '.#.']), 2),
  (_shape(['.#.', '###']), 2),
  (_shape(['##.', '.##']), 1),
  (_shape(['.##', '##.']), 1),
];

/// Blocks that feel the same to the player, whichever way they are turned.
enum BlockKind {
  single('single'),
  two('two'),
  three('three'),
  four('four'),
  five('five'),
  square('square'),
  bigSquare('big_square'),
  corner('corner'),
  l('l'),
  t('t'),
  z('z');

  const BlockKind(this.id);

  /// Its name in the statistics and in tests (`mix_...`, see Rules).
  final String id;
}

/// The kind of each of [kShapes], in the same order.
const kKinds = [
  BlockKind.single,
  BlockKind.two,
  BlockKind.two,
  BlockKind.three,
  BlockKind.three,
  BlockKind.four,
  BlockKind.four,
  BlockKind.five,
  BlockKind.five,
  BlockKind.square,
  BlockKind.bigSquare,
  BlockKind.corner,
  BlockKind.corner,
  BlockKind.corner,
  BlockKind.corner,
  BlockKind.l,
  BlockKind.l,
  BlockKind.l,
  BlockKind.l,
  BlockKind.l,
  BlockKind.l,
  BlockKind.t,
  BlockKind.t,
  BlockKind.z,
  BlockKind.z,
];

/// The number of a block in [kShapes], -1 for one from another version.
int shapeOf(Piece piece) =>
    kShapes.indexWhere((s) => listEquals(s.$1, piece.cells));
