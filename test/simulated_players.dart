/// Simulated players, from careless to nearly perfect, for difficulty_test.dart.
library;

import 'dart:math';

import 'package:blox/game/game_state.dart';
import 'package:blox/game/piece.dart';

/// Rows of bits; quick enough to play thousands of games.
typedef Move = (int slot, int row, int col);
final big = [
  [7, 7, 7],
  [31],
  [1, 1, 1, 1, 1],
  [3, 3],
];
bool fits(List<int> b, List<int> s, int w) {
  for (var r = 0; r <= 8 - s.length; r++) {
    for (var c = 0; c <= 8 - w; c++) {
      var ok = true;
      for (var k = 0; k < s.length && ok; k++) {
        ok = b[r + k] & (s[k] << c) == 0;
      }
      if (ok) return true;
    }
  }
  return false;
}

int bits(int x) {
  var n = 0;
  while (x != 0) {
    x &= x - 1;
    n++;
  }
  return n;
}

double value(List<int> b) {
  var edges = 0, fill = 0;
  for (var r = 0; r < 8; r++) {
    fill += bits(b[r]);
    edges += bits((b[r] ^ (b[r] >> 1)) & 127) + bits(~b[r] & 129);
    if (r > 0) edges += bits(b[r] ^ b[r - 1]);
  }
  edges += bits(~b[0] & 255) + bits(~b[7] & 255);
  var v = -edges * 1.0 - fill * 0.6;
  if (!fits(b, big[0], 3)) v -= 12;
  if (!fits(b, big[1], 5)) v -= 5;
  if (!fits(b, big[2], 1)) v -= 5;
  return v;
}

(List<int>, int)? put(List<int> b, List<int> s, int r, int c) {
  for (var k = 0; k < s.length; k++) {
    if (b[r + k] & (s[k] << c) != 0) return null;
  }
  final n = List.of(b);
  for (var k = 0; k < s.length; k++) {
    n[r + k] |= s[k] << c;
  }
  var cols = 255, lines = 0;
  for (final x in n) {
    cols &= x;
  }
  lines = bits(cols);
  for (var k = 0; k < 8; k++) {
    if (n[k] == 255) {
      lines++;
      n[k] = 0;
    } else {
      n[k] &= ~cols;
    }
  }
  return (n, lines);
}

List<int> rowsOf(GameState g) => [
  for (var r = 0; r < 8; r++)
    [
      for (var c = 0; c < 8; c++)
        if (!g.board.isEmpty(r, c)) 1 << c,
    ].fold(0, (a, b) => a | b),
];
List<int> maskOf(Piece p) => [
  for (var r = 0; r < p.rows; r++)
    [
      for (final c in p.cells)
        if (c.row == r) 1 << c.col,
    ].fold(0, (a, b) => a | b),
];

class Bot {
  /// [noise] blurs its judgement, [slip] is how often it just drops a piece
  /// somewhere, [ahead] plans the whole hand (this many ideas at a time).
  Bot(this.name, {required this.noise, this.slip = 0, this.ahead = 0});
  final String name;
  final double noise, slip;
  final int ahead;

  List<(Move, List<int>, double)> _moves(
    List<int> b,
    List<Piece?> tray,
    int used,
    Random r,
  ) {
    final out = <(Move, List<int>, double)>[];
    for (var i = 0; i < 3; i++) {
      final p = tray[i];
      if (p == null || used & (1 << i) != 0) continue;
      final m = maskOf(p);
      for (var y = 0; y <= 8 - p.rows; y++) {
        for (var x = 0; x <= 8 - p.cols; x++) {
          final n = put(b, m, y, x);
          if (n == null) continue;
          out.add((
            (i, y, x),
            n.$1,
            value(n.$1) +
                n.$2 * 9 +
                (noise == 0
                    ? 0
                    : noise * (r.nextDouble() + r.nextDouble() - 1)),
          ));
        }
      }
    }
    return out;
  }

  Move pick(GameState g, Random r) {
    final b = rowsOf(g), all = _moves(b, g.tray, 0, r);
    if (slip > 0 && r.nextDouble() < slip) return all[r.nextInt(all.length)].$1;
    all.sort((a, b) => b.$3.compareTo(a.$3));
    if (ahead == 0) return all.first.$1;
    final n = g.tray.whereType<Piece>().length;
    var beam = [
      for (final m in all.take(ahead)) (m.$1, m.$2, m.$3, 1 << m.$1.$1),
    ];
    for (var d = 1; d < n; d++) {
      final next = <(Move, List<int>, double, int)>[];
      for (final s in beam) {
        final base = value(s.$2);
        for (final m in _moves(s.$2, g.tray, s.$4, r)) {
          next.add((s.$1, m.$2, s.$3 - base + m.$3, s.$4 | (1 << m.$1.$1)));
        }
      }
      if (next.isEmpty) return beam.first.$1;
      next.sort((a, b) => b.$3.compareTo(a.$3));
      beam = next.take(ahead).toList();
    }
    return beam.first.$1;
  }
}

final weak = Bot('weak', noise: 22, slip: .12);
final average = Bot('average', noise: 9, slip: .02);
final strong = Bot('strong', noise: 7, slip: .005, ahead: 3);
final perfect = Bot('perfect', noise: 3, ahead: 6);
