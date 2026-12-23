import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:block_royale/services/pacing.dart';
import 'package:flutter_test/flutter_test.dart';

/// Real effect sizes: how much three wordings of the same message differed
/// for real readers (Upworthy Research Archive, see test/data/README.md).
final sets = [
  for (final s in jsonDecode(
    File('test/data/upworthy_effects.json').readAsStringSync(),
  ) as List)
    [for (final v in s as List) (v as num).toDouble()],
];

/// Share of offers accepted over each simulated player's first [n] offers,
/// when each player's yes-rates follow one real test's effect sizes.
double run(String policy, int n, {int players = 1500}) {
  var yes = 0, total = 0;
  for (var p = 0; p < players; p++) {
    final r = Random(p * 7 + 3);
    final rel = sets[r.nextInt(sets.length)];
    final base = 0.15 + r.nextDouble() * 0.30;
    final rate = [for (final x in rel) min(0.95, base * x)];
    final pacer = Pacer(random: Random(p * 13 + 1));
    final best = [0, 1, 2].reduce((a, b) => rate[a] >= rate[b] ? a : b);
    for (var i = 0; i < n; i++) {
      final s = switch (policy) {
        'random' => r.nextInt(3),
        'best' => best,
        _ => pacer.pick(0, 2),
      };
      final ok = r.nextDouble() < rate[s];
      if (policy == 'model') pacer.learn(0, s, 2, yes: ok);
      if (ok) yes++;
      total++;
    }
  }
  return yes / total;
}

void main() {
  test('on real wording effects the model beats random and improves', () {
    expect(sets.length, 3000);
    final random30 = run('random', 30);
    final model10 = run('model', 10);
    final model30 = run('model', 30);
    final best30 = run('best', 30);
    // ignore: avoid_print
    print(
      'accepted: random $random30, model@10 $model10, model@30 $model30, '
      'best possible $best30',
    );
    expect(model30, greaterThan(random30 + 0.015));
    expect(model30, greaterThan(model10)); // keeps learning
    expect(model30, lessThan(best30)); // sanity: can't beat knowing the answer
  });
}
