import 'dart:convert';
import 'dart:math';

import 'package:blox/services/pacing.dart';
import 'package:flutter_test/flutter_test.dart';

/// Does the model that picks the wording of ad offers do what it claims?
/// Larger runs of the same experiments are quoted in lib/services/pacing.dart.

double gauss(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

/// Mean gain in accepted offers over random wording, in points, and its 95%
/// margin. Each player likes the three wordings by a different amount
/// ([taste], in logits). [restart] saves and reloads the model after every
/// answer, as a phone that closes the app each time would.
(double, double) gain({
  required double taste,
  required int offers,
  int players = 1200,
  bool restart = false,
}) {
  final r = Random(11);
  var sum = 0.0, squares = 0.0;
  for (var p = 0; p < players; p++) {
    final base = -0.4 + gauss(r);
    final rate = [
      for (var s = 0; s < 3; s++) 1 / (1 + exp(-(base + taste * gauss(r)))),
    ];
    var model = Pacer(random: Random(r.nextInt(1 << 31)));
    var got = 0.0;
    for (var i = 0; i < offers; i++) {
      final s = model.pick(1, 2);
      got += rate[s]; // the chance itself: less noise than counting answers
      model.learn(1, s, 2, yes: r.nextDouble() < rate[s]);
      if (restart) {
        model = Pacer(random: Random(r.nextInt(1 << 31)))..load(model.save());
      }
    }
    final d = 100 * (got / offers - (rate[0] + rate[1] + rate[2]) / 3);
    sum += d;
    squares += d * d;
  }
  final mean = sum / players;
  return (mean, 1.96 * sqrt((squares / players - mean * mean) / players));
}

/// Chance that Beta([a], [b]) number 0 is the largest, by integration.
double chanceToWin(List<(double, double)> shapes) {
  const n = 4000;
  final pdf = [
    for (final (a, b) in shapes)
      [
        for (var i = 0; i < n; i++)
          exp((a - 1) * log((i + 0.5) / n) + (b - 1) * log(1 - (i + 0.5) / n)),
      ],
  ];
  final total = [for (final f in pdf) f.reduce((x, y) => x + y)];
  final below = List.filled(shapes.length, 0.0);
  var win = 0.0;
  for (var i = 0; i < n; i++) {
    var others = 1.0;
    for (var k = 0; k < shapes.length; k++) {
      final p = pdf[k][i] / total[k];
      if (k > 0) others *= below[k] + p / 2;
      below[k] += p;
    }
    win += pdf[0][i] / total[0] * others;
  }
  return win;
}

void main() {
  test('picks each wording exactly as often as the maths says', () {
    final model = Pacer(random: Random(3));
    // Wording 0: yes, yes, no. Wording 1: no. Wording 2: never shown.
    model
      ..learn(1, 0, 2, yes: true)
      ..learn(1, 0, 2, yes: true)
      ..learn(1, 0, 2, yes: false)
      ..learn(1, 1, 2, yes: false);
    // The same by hand: old answers fade by 5% with each new one, a prior
    // worth two answers at 25%, borrowed with a weight of 6 * 4 / (4 + n).
    (double, double) posterior(double y, double n) {
      final pooled = (y + 2 * 0.25) / (y + n + 2);
      final k = 24 / (4 + y + n);
      return (y + k * pooled, n + k * (1 - pooled));
    }

    final hand = [
      posterior((1 * 0.95 + 1) * 0.95, 1),
      posterior(0, 1),
      posterior(0, 0),
    ];
    for (final (s, (a, b)) in hand.indexed) {
      expect(model.chance(1, s, 2), closeTo(a / (a + b), 1e-9));
    }
    const draws = 40000;
    final picks = [0, 0, 0];
    for (var i = 0; i < draws; i++) {
      picks[model.pick(1, 2)]++;
    }
    for (var s = 0; s < 3; s++) {
      final sharp = [
        for (final i in [s, (s + 1) % 3, (s + 2) % 3])
          (hand[i].$1 * 4, hand[i].$2 * 4),
      ];
      expect(picks[s] / draws, closeTo(chanceToWin(sharp), 0.012));
    }
  });

  test('gets more offers accepted, more so with every answer', () {
    final (at10, m10) = gain(taste: 0.9, offers: 10);
    final (at30, m30) = gain(taste: 0.9, offers: 30);
    final (at100, m100) = gain(taste: 0.9, offers: 100);
    // ignore: avoid_print
    print(
      'accepted offers, points over random wording: '
      '10 offers +${at10.toStringAsFixed(1)} (±${m10.toStringAsFixed(1)}), '
      '30 +${at30.toStringAsFixed(1)} (±${m30.toStringAsFixed(1)}), '
      '100 +${at100.toStringAsFixed(1)} (±${m100.toStringAsFixed(1)})',
    );
    expect(at10 - m10, greaterThan(1.5));
    expect(at30 - m30, greaterThan(at10));
    expect(at100 - m100, greaterThan(at30));
  });

  test('small differences still pay off, and none does no harm', () {
    final (small, margin) = gain(taste: 0.35, offers: 60, players: 2500);
    expect(small - margin, greaterThan(0.5));
    final (none, _) = gain(taste: 0, offers: 60);
    expect(none, closeTo(0, 1e-9));
  });

  test('closing the app after every answer costs nothing', () {
    final (kept, a) = gain(taste: 0.9, offers: 60);
    final (reloaded, b) = gain(taste: 0.9, offers: 60, restart: true);
    expect(reloaded, closeTo(kept, a + b));
  });

  test('follows a player whose taste changes', () {
    final r = Random(9);
    var late = 0;
    const players = 400;
    for (var p = 0; p < players; p++) {
      final model = Pacer(random: Random(r.nextInt(1 << 31)));
      for (var i = 0; i < 175; i++) {
        final rate = i < 100 ? const [0.6, 0.2, 0.25] : const [0.2, 0.6, 0.25];
        final s = model.pick(1, 2);
        model.learn(1, s, 2, yes: r.nextDouble() < rate[s]);
        if (i >= 150 && s == 1) late++;
      }
    }
    // 50 offers after the change, the new favourite leads clearly.
    expect(late / players / 25, greaterThan(0.55));
  });

  group('sitting out', () {
    /// Shares of pop-ups shown and of ads kept over 200 lost games, for
    /// players who say yes with probability [yes].
    (double, double) play(double yes) {
      final r = Random(5);
      var shown = 0, ads = 0, all = 0;
      const players = 300, games = 200;
      for (var p = 0; p < players; p++) {
        final model = Pacer(random: Random(r.nextInt(1 << 31)));
        for (var g = 0; g < games; g++) {
          final high = r.nextDouble() < 0.35;
          final mood = (high ? 1 : 0) | 2, skip = high ? null : 1;
          final accepts = r.nextDouble() < yes;
          if (accepts) all++;
          if (model.rest(0, mood, highStakes: high, skip: skip)) continue;
          shown++;
          if (accepts) ads++;
          final s = model.pick(0, mood, skip: skip);
          model.learn(0, s, mood, yes: accepts);
        }
      }
      return (shown / players / games, all == 0 ? 1 : ads / all);
    }

    test('spares those who never accept, without losing the others', () {
      final (never, _) = play(0);
      expect(never, inInclusiveRange(0.4, 0.65));
      final (_, some) = play(0.1); // one yes in ten
      expect(some, greaterThan(0.8));
      final (often, most) = play(0.3);
      expect(often, greaterThan(0.98));
      expect(most, greaterThan(0.98));
    });
  });

  test('a wording that makes no sense right now is never picked', () {
    final model = Pacer(random: Random(1));
    for (var i = 0; i < 50; i++) {
      model.learn(0, 1, 2, yes: true); // the favourite by far
    }
    for (var i = 0; i < 500; i++) {
      expect(model.pick(0, 2, skip: 1), isNot(1));
      expect(model.pick(0, 2, skip: 0), isNot(0));
    }
    expect(model.pick(0, 2), 1);
  });

  test('no saved state, however damaged, can break it', () {
    final r = Random(4);
    final model = Pacer(random: r);
    for (var i = 0; i < 300; i++) {
      model.learn(i % 3, r.nextInt(3), r.nextInt(4), yes: r.nextBool());
    }
    final good = model.save();
    for (var i = 0; i < 3000; i++) {
      final raw = base64Url.decode(base64Url.normalize(good)).toList();
      switch (i % 4) {
        case 0: // flipped bytes
          for (var k = 0; k < 4; k++) {
            raw[r.nextInt(raw.length)] = r.nextInt(256);
          }
        case 1: // cut short
          raw.length = r.nextInt(raw.length);
        case 2: // extra bytes
          raw.addAll([for (var k = 0; k < r.nextInt(9); k++) r.nextInt(256)]);
        default: // another version
          raw[0] = r.nextInt(256);
      }
      final text = i % 7 == 0
          ? String.fromCharCodes([for (final b in raw) 32 + b % 90])
          : base64Url.encode(raw);
      final loaded = Pacer(random: r)..load(text);
      for (var slot = 0; slot < Pacer.slots; slot++) {
        expect(loaded.pick(slot, i % 4), inInclusiveRange(0, 2));
        expect(loaded.chance(slot, i % 3, i % 4), inExclusiveRange(0, 1));
      }
    }
  });
}
