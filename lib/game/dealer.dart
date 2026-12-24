import 'dart:math';

import 'board.dart';
import 'piece.dart';
import 'rules.dart';

/// Chooses the pieces the player gets.
///
/// *Fair, never cruel.* The mix of shapes follows [challenge], which follows
/// how the game goes and how well this player usually does. It never looks at
/// ads, and it never deals a hand it knows can't be finished: whenever it can
/// find one, all three pieces fit on the board in some order.
class Dealer {
  Dealer([Random? random, Rules? rules])
    : _random = random ?? Random(),
      rules = rules ?? Rules.usual;

  final Random _random;

  /// The usual numbers, or those of a test. The promise above holds for all.
  Rules rules;

  static const handSize = 3;

  /// The mix in the middle, neither light nor heavy. Journey keeps to it:
  /// there the levels themselves get harder.
  static const even = 0.5;

  /// How hard the next hand should be, 0 (kind) to 1 (demanding).
  ///
  /// * The first hands are easy, then it rises with [score], up to a limit.
  /// * It comes in waves: a harder stretch, then a rest.
  /// * [skill] (0 new, 1 strong) sets how fast it rises and how far.
  /// * [assist] (0 to 2, after poor games) takes some of it away again.
  static double challenge({
    required int score,
    required int hands,
    required double skill,
    int assist = 0,
    Rules? rules,
  }) {
    // Tuned with simulated players, see docs/DIFFICULTY.md and
    // test/difficulty_test.dart.
    final r = rules ?? Rules.usual;
    double between(Knob a, Knob b) => r[a] + (r[b] - r[a]) * skill;
    final start = r[Knob.hardStart];
    final top = between(Knob.hardNew, Knob.hardStrong);
    final points = between(Knob.hardPointsNew, Knob.hardPointsStrong);
    final rise = 1 - exp(-score / points);
    final wave =
        r[Knob.waveSize] * rise * sin(2 * pi * hands / r[Knob.waveHands]);
    return (start + (top - start) * rise + wave - r[Knob.helpStep] * assist)
        .clamp(0, 1)
        .toDouble();
  }

  /// Above [even] the mix gets heavier faster than it gets lighter below.
  static const _steep = 2.3;

  /// 0 (new) to 1 (strong) for a player whose Classic games usually end
  /// around [usualScore].
  static double skillFor(num usualScore) =>
      (log(max(usualScore, 1) / 300) / log(20)).clamp(0, 1).toDouble();

  /// How much a shape weighs on the board: single blocks fit anywhere, a 3x3
  /// needs real room.
  static double _load(int size) => switch (size) {
    1 => -1.6,
    2 => -1.1,
    3 => -0.3,
    4 => 0.3,
    5 => 1.0,
    _ => 1.5,
  };

  /// One piece of the mix for [challenge], at most [maxSize] blocks big.
  Piece piece(double challenge, {int maxSize = 99}) {
    final off = challenge - even;
    final lean = 2 * off * (off > 0 ? _steep : 1);
    final weights = [
      for (final (i, (cells, _)) in kShapes.indexed)
        cells.length > maxSize
            ? 0.0
            : rules.weights[i] * exp(lean * _load(cells.length)),
    ];
    var roll = _random.nextDouble() * weights.fold(0.0, (a, b) => a + b);
    var i = 0;
    while (i < weights.length - 1 && (roll -= weights[i]) >= 0) {
      i++;
    }
    while (weights[i] == 0) {
      i--;
    }
    return Piece(kShapes[i].$1, _random.nextInt(7));
  }

  /// Three pieces for [board].
  List<Piece> hand(Board board, double challenge) {
    final fill = board.fillRatio;
    // The search for a hand that can be finished has a limit, so that a full
    // board never makes the game wait.
    var steps = _maxSteps;
    final crowded = fill > 0.65 - 0.2 * challenge;
    // Kind moments: a line to finish, and one small piece on a full board.
    final help = rules[Knob.lineHelp];
    final helpChance = (crowded ? 2 * help : help) * (1.1 - challenge);
    final easeIn = _random.nextDouble() > challenge * challenge;
    List<Piece>? playable;
    for (var attempt = 0; attempt < 40 && steps > 0; attempt++) {
      // The longer the search, the smaller the pieces.
      final maxSize = attempt < 16 ? 99 : (attempt < 28 ? 4 : 3);
      final c = attempt < 16 ? challenge : 0.0;
      final hand = [
        for (var i = 0; i < handSize; i++)
          piece(
            c,
            maxSize: crowded && easeIn && i == 0 ? min(4, maxSize) : maxSize,
          ),
      ];
      // Sometimes swap one piece for one that can finish a line right now.
      if (fill > 0.25 && _random.nextDouble() < helpChance) {
        final helpful = _lineFinisher(board, c);
        if (helpful != null) hand[_random.nextInt(handSize)] = helpful;
      }
      final search = _Search(board, hand, min(steps, 6000));
      if (search.run()) return hand..shuffle(_random);
      steps -= search.steps;
      if (playable == null && hand.any(board.fitsAnywhere)) playable = hand;
    }
    // No complete hand found: at least one piece can be played.
    return playable ??
        [
          const Piece([Cell(0, 0)], 0),
          piece(0, maxSize: 3),
          piece(0, maxSize: 3),
        ];
  }

  Piece? _lineFinisher(Board board, double challenge) {
    for (var i = 0; i < 10; i++) {
      final p = piece(challenge);
      for (var r = 0; r <= board.size - p.rows; r++) {
        for (var c = 0; c <= board.size - p.cols; c++) {
          if (board.linesIfPlaced(p, r, c) > 0) return p;
        }
      }
    }
    return null;
  }

  static const _maxSteps = 24000;

  /// Whether every piece of [hand] can be placed, in some order, counting the
  /// lines that clear on the way.
  static bool canFinish(Board board, List<Piece> hand) =>
      _Search(board, hand, _maxSteps).run();
}

/// Tries every order and place, on rows of bits.
class _Search {
  _Search(Board board, List<Piece> hand, this.maxSteps)
    : size = board.size,
      full = (1 << board.size) - 1,
      cols = [for (final p in hand) p.cols],
      shapes = [
        for (final p in hand)
          [
            for (var r = 0; r < p.rows; r++)
              _bits([
                for (final c in p.cells)
                  if (c.row == r) c.col,
              ]),
          ],
      ],
      start = [
        for (var r = 0; r < board.size; r++)
          _bits([
            for (var c = 0; c < board.size; c++)
              if (!board.isEmpty(r, c)) c,
          ]),
      ];

  static int _bits(List<int> columns) =>
      columns.fold(0, (bits, c) => bits | 1 << c);

  final int size, full, maxSteps;
  final List<int> cols, start;
  final List<List<int>> shapes;
  int steps = 0;

  bool run() => _place(start, (1 << shapes.length) - 1);

  bool _place(List<int> rows, int left) {
    if (left == 0) return true;
    for (var i = 0; i < shapes.length; i++) {
      if (left & (1 << i) == 0) continue;
      final shape = shapes[i], rest = left & ~(1 << i);
      for (var r = 0; r <= size - shape.length; r++) {
        for (var c = 0; c <= size - cols[i]; c++) {
          var free = true;
          for (var k = 0; k < shape.length && free; k++) {
            free = rows[r + k] & (shape[k] << c) == 0;
          }
          if (!free) continue;
          if (rest == 0) return true;
          if (++steps > maxSteps) return false;
          final next = List.of(rows);
          var columns = full;
          for (var k = 0; k < shape.length; k++) {
            next[r + k] |= shape[k] << c;
          }
          for (final row in next) {
            columns &= row;
          }
          for (var k = 0; k < size; k++) {
            next[k] = next[k] == full ? 0 : next[k] & ~columns;
          }
          if (_place(next, rest)) return true;
        }
      }
    }
    return false;
  }
}
