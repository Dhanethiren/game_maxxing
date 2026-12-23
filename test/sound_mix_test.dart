import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:blox/audio/sound_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Mixes the real sound files the way the game plays them, and checks what a
/// player would hear.

const rate = 44100;
final Map<String, dynamic> mix = jsonDecode(
  File('assets/sounds/mix.json').readAsStringSync(),
);
final _files = <String, Float32List>{};

/// A sound file as samples from -1 to 1.
Float32List load(String name) => _files.putIfAbsent(name, () {
  final bytes = File('assets/sounds/$name.wav').readAsBytesSync();
  final pcm = ByteData.sublistView(bytes, 44);
  return Float32List.fromList([
    for (var i = 0; i + 1 < pcm.lengthInBytes; i += 2)
      pcm.getInt16(i, Endian.little) / 32768,
  ]);
});

/// One sound: when it starts, which file, how loud.
typedef Note = (Duration at, String file, double volume);

Float32List render(List<Note> notes) {
  var length = 0;
  int start(Duration d) => d.inMicroseconds * rate ~/ 1000000;
  for (final (at, file, _) in notes) {
    length = max(length, start(at) + load(file).length);
  }
  final out = Float32List(length);
  for (final (at, file, volume) in notes) {
    final wave = load(file), from = start(at);
    final gain = volume * (mix[file] as num);
    for (var i = 0; i < wave.length; i++) {
      out[from + i] += wave[i] * gain;
    }
  }
  return out;
}

double peak(Float32List x) {
  var m = 0.0;
  for (final v in x) {
    m = max(m, v.abs());
  }
  return m;
}

/// A clear exactly as SoundService and the game screen play it.
List<Note> clear(
  int lines,
  int combo, {
  int tock = 0,
  bool gem = false,
  bool perfect = false,
}) => [
  (Duration.zero, 'place_$tock', 1),
  (
    Duration.zero,
    'clear_${combo.clamp(1, 8)}',
    SoundService.chimeVolume(lines, perfect: perfect),
  ),
  if (SoundService.hasSweep(lines, perfect: perfect))
    (Duration.zero, 'sweep', 1),
  if (SoundService.linesFile(lines) case final file? when !perfect)
    (Duration.zero, file, 1),
  if (perfect) (Duration.zero, 'perfect', 1),
  if (gem) (SoundService.gemDelay, 'coin', SoundService.gemVolume),
];

/// What a small phone speaker gives of [x]: hardly anything below 300 Hz.
Float32List phone(Float32List x) {
  const rc = 1 / (2 * pi * 300), a = rc / (rc + 1 / rate);
  final out = Float32List(x.length);
  var low = 0.0, before = 0.0;
  for (var i = 0; i < x.length; i++) {
    low = a * (low + x[i] - before);
    before = x[i];
    out[i] = low;
  }
  return out;
}

double energy(Iterable<double> x) => x.fold(0, (sum, v) => sum + v * v);

double decibels(double energy) => 10 * log(energy + 1e-12) / ln10;

void main() {
  test('no combination of sounds ever crackles (stays under full volume)', () {
    var loudest = 0.0;
    var what = '';
    void check(String name, List<Note> notes) {
      final p = peak(render(notes));
      if (p > loudest) (loudest, what) = (p, name);
      expect(p, lessThan(1), reason: name);
    }

    for (var combo = 1; combo <= 8; combo++) {
      for (var lines = 1; lines <= 6; lines++) {
        for (final gem in [false, true]) {
          for (var tock = 0; tock < 3; tock++) {
            check(
              '$lines lines, combo $combo, tock $tock, gem $gem',
              clear(lines, combo, tock: tock, gem: gem),
            );
          }
        }
      }
      for (var tock = 0; tock < 3; tock++) {
        for (final gem in [false, true]) {
          check(
            'perfect clear, combo $combo, gem $gem',
            clear(2, combo, tock: tock, perfect: true, gem: gem),
          );
        }
      }
    }
    // What may follow a clear waits until it has had its moment.
    for (var lines = 1; lines <= 6; lines++) {
      final after = SoundService.after(lines);
      for (final combo in [1, 4, 8]) {
        final notes = clear(lines, combo);
        for (final next in ['levelup', 'coin', 'gameover']) {
          check('$lines lines, then $next', [...notes, (after, next, 1)]);
        }
        const beat = Duration(milliseconds: 250); // a finished Journey level
        check('$lines lines, then level complete', [
          ...notes,
          (after + beat, 'perfect', 1),
          (after + beat + const Duration(milliseconds: 900), 'levelup', 1),
        ]);
      }
    }
    // ignore: avoid_print
    print('loudest mix: ${loudest.toStringAsFixed(2)} ($what)');
  });

  test('3 and 4 lines are the jumps, 5 and 6 grow on in small steps', () {
    // Over all combos: each chime sounds a little different with the rest.
    final level = [
      for (var lines = 1; lines <= 6; lines++)
        decibels(
          [
                for (var combo = 1; combo <= 8; combo++)
                  energy(phone(render(clear(lines, combo)))),
              ].reduce((a, b) => a + b) /
              (8 * rate),
        ),
    ];
    // ignore: avoid_print
    print(
      'dB for 1-6 lines: ${level.map((l) => l.toStringAsFixed(1)).join(', ')}',
    );
    double step(int lines) => level[lines - 1] - level[lines - 2];
    expect(step(2).abs(), lessThan(0.5), reason: '1 and 2 as before');
    expect(step(3), greaterThan(1.8), reason: '3 lines are a jump');
    expect(step(4), greaterThan(1), reason: '4 lines are one more');
    for (final lines in [5, 6]) {
      expect(step(lines), inInclusiveRange(0.4, 0.8), reason: '$lines lines');
    }
  });

  test('each big clear lasts longer than the one before', () {
    for (var lines = 3; lines <= 6; lines++) {
      expect(
        load('lines_$lines').length,
        greaterThan(load('lines_${lines - 1}').length),
      );
    }
  });

  test('a big clear is one flowing swell, never a second hit', () {
    // Version 2.2.0 went down by 4 to 5 dB and then struck again, which felt
    // like a jolt.
    for (var lines = 3; lines <= 6; lines++) {
      final wave = phone(render(clear(lines, 1)));
      final levels = [
        for (var ms = 0; ms < 1600; ms += 10)
          decibels(energy(wave.skip(ms * rate ~/ 1000).take(rate * 3 ~/ 100))),
      ];
      final deepest = [
        for (final (i, level) in levels.indexed)
          min(levels.take(i + 1).reduce(max), levels.skip(i).reduce(max)) -
              level,
      ].reduce(max);
      expect(deepest, lessThan(3), reason: '$lines lines');
    }
  });
}
