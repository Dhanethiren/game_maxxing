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
  (Duration.zero, 'sweep', 1),
  if (SoundService.linesFile(lines) case final file? when !perfect)
    (Duration.zero, file, 1),
  if (perfect) (Duration.zero, 'perfect', 1),
  if (gem) (SoundService.gemDelay, 'coin', SoundService.gemVolume),
];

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

  test('every extra line is the same step louder, without a jump', () {
    for (var lines = 3; lines <= 6; lines++) {
      final step =
          peak(load('lines_$lines')) / peak(load('lines_${lines - 1}'));
      expect(20 * log(step) / ln10, closeTo(1.5, 0.01), reason: '$lines lines');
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
}
