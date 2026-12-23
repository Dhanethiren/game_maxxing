/*
 * Blox!'s sound design: every sound in the game is made from this file.
 *
 * Soft wooden "tock" for placing, glassy pentatonic bells that climb with
 * each combo, a family of multi-line sounds that grows with every extra line
 * cleared at once, a filtered-noise whoosh, celebratory runs and a slow pad
 * loop. All melodic sounds use C major pentatonic, so they never clash.
 *
 *   node tool/sound/render.js         # writes assets/sounds/*.wav + mix.json
 *   node tool/sound/build_studio.js   # rebuilds the Sound Studio page
 *
 * Tune values by ear in the Sound Studio (link in docs/SOUNDS.md); change
 * how a sound is built here. Each sound's render(p, g, x) gets its params
 * `p`, the global params `g` and helpers `x` = { index, sr, hz(degree),
 * midi(note), core }, and returns a mono Float32Array.
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory;
  else root.SoundConfig = factory;
})(typeof self !== 'undefined' ? self : this, function (core) {
  'use strict';
  const { lowpass, warm, reverb, finish, bell, sequence, silence, gauss, rngFor } = core;

  /**
   * The punch of a big clear: a soft mallet drum whose pitch drops into the
   * note `f`. A short knock two octaves up and a snap carry it on a phone
   * speaker, which can't play the low note.
   */
  function thump(f, dur, sr, seed) {
    const n = Math.round(dur * sr);
    const y = new Float32Array(n);
    let low = 0;
    let mid = 0;
    for (let i = 0; i < n; i++) {
      const t = i / sr;
      low += (2 * Math.PI * f * (1 + 1.7 * Math.exp(-t / 0.02))) / sr;
      mid += (2 * Math.PI * 4 * f * (1 + 0.9 * Math.exp(-t / 0.011))) / sr;
      const env = Math.min(1, t / 0.0025);
      y[i] =
        0.6 * Math.tanh(2 * env * Math.exp(-t / (dur * 0.26)) * (Math.sin(low) + 0.6 * Math.sin(2 * low))) +
        0.75 * env * Math.exp(-t / 0.05) * Math.sin(mid);
    }
    core.mixInto(y, core.noiseHit({ dur: 0.1, decay: 0.017, low: 700, high: 4600, seed: seed, sr: sr }), 0, sr, 0.4);
    return y;
  }

  /**
   * Evens out the peaks of a dense sound so all of it can be louder. Looks a
   * few milliseconds ahead and turns the level down smoothly: no crackle.
   */
  function limit(x, ceiling, release, sr) {
    const look = Math.round(0.005 * sr);
    const n = x.length;
    const need = new Float32Array(n + look).fill(1);
    for (let i = 0; i < n; i++) need[i] = Math.min(1, ceiling / Math.max(1e-9, Math.abs(x[i])));
    const down = 1 - Math.exp(-1 / (0.0012 * sr));
    const up = 1 - Math.exp(-1 / (release * sr));
    const queue = new Int32Array(n + look); // rising gains; the front is the lowest ahead
    const y = new Float32Array(n);
    let head = 0;
    let tail = 0;
    let g = 1;
    for (let i = 0; i < n + look; i++) {
      while (tail > head && need[queue[tail - 1]] >= need[i]) tail--;
      queue[tail++] = i;
      if (queue[head] < i - look) head++;
      if (i < look) continue;
      const low = need[queue[head]];
      g += (low - g) * (low < g ? down : up);
      y[i - look] = x[i - look] * g;
    }
    return y;
  }

  /**
   * Scales `x` so that its loudest moment (80 ms) has the level `db`, heard
   * the way a phone speaker plays it: without the deep notes.
   */
  function setLevel(x, db, sr) {
    const heard = core.highpass(core.highpass(x, 350, sr), 350, sr);
    const win = Math.round(0.08 * sr);
    let sum = 0;
    let best = 1e-12;
    for (let i = 0; i < heard.length; i++) {
      sum += heard[i] * heard[i];
      if (i >= win) sum -= heard[i - win] * heard[i - win];
      if (sum > best) best = sum;
    }
    const g = Math.pow(10, db / 20) / Math.sqrt(best / win);
    for (let i = 0; i < x.length; i++) x[i] *= g;
    return x;
  }

  /** A soft band of noise that rises into `peakAt` seconds, then fades fast. */
  function airSwell(peakAt, dur, sr, seed) {
    const y = core.bandpass(core.noise(dur, sr, seed), 700, 5200, sr);
    for (let i = 0; i < y.length; i++) {
      const t = i / sr;
      y[i] *= t < peakAt ? Math.pow(t / peakAt, 2) : Math.exp(-(t - peakAt) / 0.12);
    }
    return y;
  }

  const PROGRESSIONS = [
    {
      name: 'Gentle home (C, Am, F, G)',
      chords: [
        [48, 55, 59, 62, 64],
        [45, 52, 55, 59, 60],
        [41, 48, 52, 55, 57],
        [43, 50, 52, 57, 60],
      ],
    },
    {
      name: 'Floating (F, G, Em, Am)',
      chords: [
        [41, 48, 52, 55, 57],
        [43, 50, 55, 57, 59],
        [40, 47, 50, 55, 59],
        [45, 52, 55, 59, 60],
      ],
    },
    {
      name: 'Still water (C, F, C, F)',
      chords: [
        [48, 55, 59, 62, 64],
        [41, 48, 52, 55, 57],
        [48, 55, 60, 62, 67],
        [41, 48, 55, 57, 60],
      ],
    },
  ];

  const sounds = [
    {
      key: 'place',
      name: 'Block lands',
      group: 'Gameplay',
      when: 'Every time a block is placed on the board. One of three slightly different pitches is picked at random.',
      files: ['place_0', 'place_1', 'place_2'],
      params: {
        pitch: [330, 180, 620, 5, 'Hz', 'Tone'],
        variety: [4, 0, 12, 0.5, '%', 'Pitch variety'],
        decay: [45, 15, 140, 1, 'ms', 'Length'],
        click: [0.25, 0, 1, 0.05, '', 'Click'],
        tone: [4200, 1200, 9000, 100, 'Hz', 'Brightness'],
        reverb: [0.12, 0, 0.6, 0.01, '', 'Echo'],
        volume: [0.55, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [1, 0, 1, 0.05, '', 'In-game volume'],
      },
      // A wooden/clay "tock": a sine with a tiny pitch drop at the hit, two
      // fast-decaying overtones and a filtered noise click.
      render(p, g, x) {
        const sr = x.sr;
        const variant = x.index;
        const ratio = [1, 1 + p.variety / 100, 1 - p.variety / 100][variant % 3];
        const f = p.pitch * ratio;
        const tau = p.decay / 1000;
        const dur = tau * 3.6 + 0.03;
        const n = Math.round(dur * sr);
        const rng = rngFor(101 + variant);
        let y = new Float32Array(n);
        const click = new Float32Array(n);
        let phase = 0;
        for (let i = 0; i < n; i++) {
          const t = i / sr;
          phase += (2 * Math.PI * f * (1 + 0.25 * Math.exp(-t / 0.006))) / sr;
          y[i] =
            Math.sin(phase) * Math.exp(-t / tau) +
            0.35 * Math.sin(3.95 * phase) * Math.exp(-t / (tau * 0.4)) +
            0.12 * Math.sin(9.1 * phase) * Math.exp(-t / (tau * 0.18));
          click[i] = gauss(rng) * Math.exp(-t / 0.0025) * p.click;
        }
        const c = lowpass(click, 2500, sr);
        for (let i = 0; i < n; i++) y[i] += c[i];
        y = lowpass(y, p.tone * g.brightness, sr);
        const att = Math.round(0.0015 * sr);
        for (let i = 0; i < att; i++) y[i] *= i / att;
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 0.6 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'pickup',
      name: 'Pick up a piece',
      group: 'Gameplay',
      when: 'When your finger touches a piece in the tray. Also the tick of the Daily Spin wheel.',
      files: ['pickup'],
      params: {
        pitch: [1400, 400, 3200, 10, 'Hz', 'Tone'],
        decay: [8, 2, 40, 1, 'ms', 'Length'],
        volume: [0.18, 0.05, 0.8, 0.01, '', 'Loudness'],
        gameVolume: [0.5, 0, 1, 0.05, '', 'In-game volume'],
      },
      render(p, g, x) {
        const sr = x.sr;
        const tau = p.decay / 1000;
        const y = silence(tau * 6, sr);
        for (let i = 0; i < y.length; i++) {
          y[i] = Math.sin((2 * Math.PI * p.pitch * i) / sr) * Math.exp(-i / sr / tau);
        }
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'invalid',
      name: "Doesn't fit",
      group: 'Gameplay',
      when: "When you let go of a piece over the board where it doesn't fit.",
      files: ['invalid'],
      params: {
        pitch: [150, 60, 420, 5, 'Hz', 'Tone'],
        decay: [40, 10, 160, 1, 'ms', 'Length'],
        volume: [0.35, 0.05, 0.9, 0.01, '', 'Loudness'],
        gameVolume: [0.6, 0, 1, 0.05, '', 'In-game volume'],
      },
      // A soft low bump, deliberately not a buzzer.
      render(p, g, x) {
        const sr = x.sr;
        const tau = p.decay / 1000;
        let y = silence(tau * 3.5, sr);
        let phase = 0;
        for (let i = 0; i < y.length; i++) {
          const t = i / sr;
          phase += (2 * Math.PI * p.pitch * (1 - 0.3 * t)) / sr;
          y[i] = Math.sin(phase) * Math.exp(-t / tau);
        }
        y = lowpass(y, 900, sr);
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'clear',
      name: 'Line clear chime',
      group: 'Clears',
      when: 'When one or more lines clear. Level 1 is the first clear; each combo step plays the next level up (8 levels).',
      files: ['clear_1', 'clear_2', 'clear_3', 'clear_4', 'clear_5', 'clear_6', 'clear_7', 'clear_8'],
      chipLabel: '×{n}',
      chipGroupLabel: 'Combo level',
      params: {
        startNote: [5, 0, 10, 1, 'note', 'Starting note'],
        stepPerCombo: [1, 1, 3, 1, 'count', 'Climb per combo'],
        noteGap: [55, 15, 160, 1, 'ms', 'Note spacing'],
        ring: [1.3, 0.3, 3, 0.05, 's', 'Ring length'],
        brightness: [1, 0.2, 2, 0.05, '×', 'Brightness'],
        body: [0.25, 0, 0.8, 0.01, '', 'Low body note'],
        reverb: [0.3, 0, 0.7, 0.01, '', 'Echo'],
        volume: [0.8, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [1, 0, 1, 0.05, '', 'In-game volume'],
      },
      // Three bell notes (a pentatonic triad), one scale step higher per
      // combo level, over a quiet octave-down body note.
      render(p, g, x) {
        const sr = x.sr;
        const i = p.startNote + x.index * p.stepPerCombo;
        const notes = [x.hz(i), x.hz(i + 2), x.hz(i + 4)];
        const gap = p.noteGap / 1000;
        const events = [[0, bell(notes[0] / 2, p.ring * 0.8, 0.3, sr), p.body]];
        notes.forEach(function (f, k) {
          events.push([k * gap, bell(f, p.ring, p.brightness * g.brightness, sr), 1]);
        });
        let y = sequence(events, p.ring + gap * 3 + 0.1, sr);
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 1.6 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'sweep',
      name: 'Light sweep whoosh',
      group: 'Clears',
      when: 'With every line clear, following the band of light along the cleared line.',
      files: ['sweep'],
      params: {
        low: [450, 80, 1500, 10, 'Hz', 'Low edge'],
        high: [2600, 800, 9000, 50, 'Hz', 'High edge'],
        length: [0.42, 0.12, 1.2, 0.01, 's', 'Length'],
        reverb: [0.2, 0, 0.6, 0.01, '', 'Echo'],
        volume: [0.32, 0.05, 0.9, 0.01, '', 'Loudness'],
        gameVolume: [0.7, 0, 1, 0.05, '', 'In-game volume'],
      },
      // Band-passed noise with a sine-squared swell. The steep 4-pole top
      // edge keeps it soft rather than hissy.
      render(p, g, x) {
        const sr = x.sr;
        const noise = core.noise(p.length + 0.08, sr, 202);
        const hi = warm(warm(noise, p.high * g.brightness, sr), p.high * g.brightness, sr);
        const lo = warm(noise, p.low, sr);
        let y = new Float32Array(noise.length);
        for (let i = 0; i < y.length; i++) {
          const t = i / sr;
          const s = Math.sin(Math.PI * Math.min(1, t / p.length));
          y[i] = (hi[i] - lo[i]) * s * s;
        }
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 0.8 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'lines',
      name: 'Multi-line clear',
      group: 'Clears',
      when: 'On top of the chime when one block clears 2 or more lines at once. 3 and 4 lines are the big moments players reach most, so they jump far ahead of 2; from 4 on, every extra line adds the same step (6 is the most one block can clear). A perfect clear plays its own sound instead.',
      files: ['lines_2', 'lines_3', 'lines_4', 'lines_5', 'lines_6'],
      chipLabels: ['2 lines', '3 lines', '4 lines', '5 lines', '6 lines'],
      chipGroupLabel: 'Lines cleared at once',
      params: {
        accentNote: [10, 7, 13, 1, 'note', 'Accent note'],
        strikeGap: [85, 40, 200, 1, 'ms', 'Strike spacing (2 lines)'],
        runSpeed: [26, 15, 70, 1, 'ms', 'Run speed (3+ lines)'],
        brightness: [1.25, 0.4, 2.2, 0.05, '×', 'Brightness'],
        impact: [0.35, 0, 1, 0.05, '', 'Drum (3+ lines)'],
        fullness: [10, 0, 14, 0.5, 'dB', 'Punch (3+ lines)'],
        chordRing: [1.8, 0.6, 4, 0.05, 's', 'Chord length'],
        shimmer: [0.6, 0, 1, 0.05, '', 'Sparkle'],
        swell: [0.5, 0, 1, 0.05, '', 'Swell (3+ lines)'],
        big: [-10.75, -18, -8, 0.25, 'dB', 'Loudness of 3 lines'],
        jump: [1.25, 0, 4, 0.25, 'dB', '4 lines louder than 3'],
        growth: [0.5, 0, 2, 0.1, 'dB', 'Louder per line after 4'],
        reverb: [0.32, 0, 0.7, 0.01, '', 'Echo'],
        volume: [0.411, 0.1, 0.9, 0.001, '', 'Loudness of 2 lines'],
        gameVolume: [0.85, 0, 1, 0.05, '', 'In-game volume'],
      },
      //   2 lines: two bright strikes and a sparkle
      //   3 lines: a full hit at once, a quick run up the scale and a second
      //            hit into a wide chord
      //   4 lines: the same with a "da-DAA": a short lead-in chord lifts the
      //            final one, over a deeper drum
      //   5, 6:    4 lines plus the same step each time: one more lead-in
      //            ("da-da-DAA"), a wider and longer chord, more sparkle, a
      //            little louder
      render(p, g, x) {
        const sr = x.sr;
        const tier = x.index + 2; // lines cleared at once
        const b = p.brightness * g.brightness;
        const a = p.accentNote; // C6 by default
        const room = function (events, wet, tail) {
          let end = 0;
          events.forEach(function (e) { end = Math.max(end, e[0] + e[1].length / sr); });
          return reverb(sequence(events, end + 0.05, sr), { sr, wet: wet, size: g.room, tail: tail });
        };

        if (tier === 2) {
          const gap = p.strikeGap / 1000;
          const ev = [];
          [[0, 2], [3, 5]].forEach(function (pr, k) {
            ev.push([k * gap, bell(x.hz(a + pr[0]), k ? 1.2 : 0.8, b, sr), 0.55]);
            ev.push([k * gap, bell(x.hz(a + pr[1]), k ? 1.3 : 0.9, b, sr), 0.5]);
          });
          for (let k = 0; k < 7 && p.shimmer > 0; k++) {
            const d = a + 2 + (k % 5) + Math.floor(k / 5) * 2;
            ev.push([gap + 0.04 + k * 0.0321, bell(x.hz(d), 0.7, b * 1.15, sr), p.shimmer * 0.42]);
          }
          return finish(room(ev, p.reverb, 1.6), p.volume, sr);
        }

        const extra = Math.max(0, tier - 4); // 0 for 3 and 4 lines, then 1, 2
        const lift = tier >= 4;
        const loud = p.big + (lift ? p.jump + p.growth * extra : 0);
        // A bell that fades out completely: these get turned up, so the end
        // of a note must not tick.
        const note = function (d, dur, bright) {
          return core.fadeOut(bell(x.hz(a + d), dur, bright, sr), dur * 0.3, sr);
        };

        // Drum and chord squeezed together, so they land as one body.
        const hit = function (degrees, drum, dur) {
          const y = core.silence(0.9, sr);
          core.mixInto(y, thump(x.hz(a + drum), dur, sr, 60 + tier + drum), 0, sr, p.impact);
          // Few loud notes hit harder than many: the others only add colour.
          degrees.forEach(function (d, k) {
            core.mixInto(y, note(d, 0.85, b), 0, sr, k < 4 ? 0.5 : 0.16);
          });
          let max = 1e-9;
          for (let i = 0; i < y.length; i++) max = Math.max(max, Math.abs(y[i]));
          const push = Math.pow(10, p.fullness / 20) / max;
          for (let i = 0; i < y.length; i++) y[i] *= push;
          return limit(y, 1, 0.014, sr);
        };

        const wet = p.reverb * 0.75;

        // 1. The hit, on the clear itself (just after the block's own "tock").
        const start = 0.004;
        const before = [[start, hit([-5, -2, 0, 2], -15, 0.36), 1]];

        // 2. The rise: a run up the scale that grows into the landing.
        const step = p.runSpeed / 1000;
        const notes = tier === 3 ? 8 : 11;
        const from = 5 - notes + extra;
        for (let k = 0; k < notes; k++) {
          const at = start + 0.07 + k * step;
          const grow = 0.13 + (0.24 * k) / notes;
          before.push([at, note(from + k, 0.42, b), grow]);
          if (lift) before.push([at, note(from + k - 5, 0.35, b * 0.8), grow * 0.5]);
        }
        let land = start + 0.07 + notes * step + 0.03;
        // "da-": short chords that climb to the final one. 4 lines have one,
        // every line after that adds another.
        for (let k = extra; lift && k >= 0; k--) {
          before.push([land, hit([-6 - k, -3 - k, -1 - k, 1 - k], -12 - k, 0.2), 0.75 - 0.05 * k]);
          land += 0.11;
        }
        if (p.swell > 0) before.push([0, airSwell(land, land + 0.4, sr, 90 + tier), p.swell * (0.5 + 0.06 * extra)]);
        // A tiny breath before the landing makes it hit harder.
        const lead = room(before, wet, 0.8);
        for (let i = 0; i < lead.length; i++) {
          const left = land - i / sr;
          if (left < 0.03) lead[i] *= 0.35 + 0.65 * Math.max(0, left / 0.03);
        }

        // 3. The landing: the second hit under a wide chord that rings on.
        const chord = (lift ? [-5, -2, 0, 2, 3, 5, 7, -10, -3] : [-5, -2, 0, 2, 3, 5, -10]).concat([-7, -8].slice(0, extra));
        const ring = p.chordRing * (lift ? 1.2 + 0.1 * extra : 1);
        const ev = [[0, hit(chord, -15, 0.45 + 0.04 * extra), 1]];
        chord.forEach(function (d) {
          ev.push([0, note(d, ring, b), 0.42 / Math.sqrt(chord.length / 7)]);
        });
        if (p.swell > 0) {
          const padDur = ring * 1.1;
          [-10, -7, -5, -3].forEach(function (d) {
            const pad = core.padNote(x.hz(a + d), padDur, sr, { attack: 0.08, release: padDur * 0.85 });
            ev.push([0, pad, p.swell * (0.18 + 0.025 * extra)]);
          });
        }

        // 4. Sparkle falling out of the chord.
        const count = tier === 3 ? 12 : 16 + 3 * extra;
        for (let k = 0; k < count && p.shimmer > 0; k++) {
          const d = 7 - (k % 5) - (Math.floor(k / 5) % 2);
          ev.push([0.09 + k * 0.034, note(d, 0.7, b * 1.1), p.shimmer * 0.4 * (1 - (0.5 * k) / count)]);
        }

        const landing = setLevel(room(ev, wet, lift ? 2 + 0.2 * extra : 1.7), loud, sr);

        const y = limit(sequence([[0, setLevel(lead, loud + 0.25, sr), 1], [land, landing, 1]], land + landing.length / sr, sr), 0.9, 0.025, sr);
        let peak = 0;
        for (let i = 0; i < y.length; i++) peak = Math.max(peak, Math.abs(y[i]));
        return finish(y, peak, sr);
      },
    },
    {
      key: 'perfect',
      name: 'Perfect clear',
      group: 'Big moments',
      when: 'When the whole board is emptied, and when a level is completed.',
      files: ['perfect'],
      params: {
        runNotes: [10, 4, 16, 1, 'count', 'Run length'],
        gap: [45, 20, 120, 1, 'ms', 'Note spacing'],
        chordRing: [2.2, 0.6, 4, 0.05, 's', 'Final chord length'],
        reverb: [0.35, 0, 0.7, 0.01, '', 'Echo'],
        volume: [0.85, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [1, 0, 1, 0.05, '', 'In-game volume'],
      },
      // A run up the scale into a held four-note chord.
      render(p, g, x) {
        const sr = x.sr;
        const gap = p.gap / 1000;
        const b = g.brightness;
        const events = [];
        for (let k = 0; k < p.runNotes; k++) {
          events.push([k * gap, bell(x.hz(5 + k), 0.9, b, sr), 0.7]);
        }
        const at = p.runNotes * gap + 0.03;
        [10, 12, 13, 14].forEach(function (n) {
          events.push([at, bell(x.hz(n), p.chordRing, b, sr), 0.8]);
        });
        let y = sequence(events, at + p.chordRing + 0.1, sr);
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 2.2 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'gameover',
      name: 'No more moves',
      group: 'Big moments',
      when: 'The moment none of your pieces fit, as the board fades to grey.',
      files: ['gameover'],
      params: {
        startNote: [9, 4, 12, 1, 'note', 'First note'],
        gap: [240, 80, 600, 5, 'ms', 'Note spacing'],
        ring: [1.8, 0.5, 4, 0.05, 's', 'Ring length'],
        warmth: [2200, 600, 8000, 50, 'Hz', 'Brightness'],
        reverb: [0.4, 0, 0.8, 0.01, '', 'Echo'],
        volume: [0.55, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [1, 0, 1, 0.05, '', 'In-game volume'],
      },
      // Three descending, low-passed bells: calm, not sad.
      render(p, g, x) {
        const sr = x.sr;
        const gap = p.gap / 1000;
        const top = p.startNote;
        const events = [top, top - 2, top - 4].map(function (n, k) {
          return [k * gap, bell(x.hz(n), p.ring, 0.4, sr), 1];
        });
        let y = sequence(events, gap * 2 + p.ring + 0.1, sr);
        y = warm(y, p.warmth * g.brightness, sr);
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 2.2 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'revive',
      name: 'Revive',
      group: 'Big moments',
      when: 'After watching the revive ad, as the fullest rows clear and play continues.',
      files: ['revive'],
      params: {
        notes: [5, 2, 10, 1, 'count', 'Notes'],
        step: [2, 1, 3, 1, 'count', 'Step between notes'],
        gap: [50, 20, 160, 1, 'ms', 'Note spacing'],
        ring: [1, 0.3, 3, 0.05, 's', 'Ring length'],
        reverb: [0.35, 0, 0.7, 0.01, '', 'Echo'],
        volume: [0.7, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [1, 0, 1, 0.05, '', 'In-game volume'],
      },
      render(p, g, x) {
        const sr = x.sr;
        const gap = p.gap / 1000;
        const events = [];
        for (let k = 0; k < p.notes; k++) {
          events.push([k * gap, bell(x.hz(5 + k * p.step), p.ring, g.brightness, sr), 0.7]);
        }
        let y = sequence(events, p.notes * gap + p.ring + 0.1, sr);
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 1.8 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'coin',
      name: 'Coins',
      group: 'Rewards',
      when: 'Small rewards: a daily goal done, a gem collected, coins doubled, free coins, a small spin prize.',
      files: ['coin'],
      params: {
        note1: [13, 8, 18, 1, 'note', 'First note'],
        note2: [15, 8, 20, 1, 'note', 'Second note'],
        gap: [70, 20, 200, 1, 'ms', 'Gap'],
        ring: [0.8, 0.2, 2, 0.05, 's', 'Ring length'],
        brightness: [1.3, 0.2, 2.5, 0.05, '×', 'Brightness'],
        reverb: [0.2, 0, 0.7, 0.01, '', 'Echo'],
        volume: [0.5, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [0.8, 0, 1, 0.05, '', 'In-game volume'],
      },
      render(p, g, x) {
        const sr = x.sr;
        const gap = p.gap / 1000;
        const br = p.brightness * g.brightness;
        let y = sequence(
          [
            [0, bell(x.hz(p.note1), p.ring * 0.75, br, sr), 1],
            [gap, bell(x.hz(p.note2), p.ring, br, sr), 1],
          ],
          gap + p.ring + 0.05,
          sr
        );
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 1.0 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'levelup',
      name: 'Level up / big reward',
      group: 'Rewards',
      when: 'Big rewards: player level up, level done, daily reward claimed, item bought, a big spin prize.',
      files: ['levelup'],
      params: {
        gap: [80, 30, 200, 1, 'ms', 'Note spacing'],
        ring: [1.2, 0.4, 3, 0.05, 's', 'Ring length'],
        reverb: [0.3, 0, 0.7, 0.01, '', 'Echo'],
        volume: [0.75, 0.1, 0.95, 0.01, '', 'Loudness'],
        gameVolume: [1, 0, 1, 0.05, '', 'In-game volume'],
      },
      // C-E-G-C arpeggio into a chord.
      render(p, g, x) {
        const sr = x.sr;
        const gap = p.gap / 1000;
        const b = g.brightness;
        const events = [5, 7, 8, 10].map(function (n, k) {
          return [k * gap, bell(x.hz(n), p.ring, b, sr), 1];
        });
        const at = 4 * gap + 0.04;
        [10, 12, 13].forEach(function (n) {
          events.push([at, bell(x.hz(n), p.ring * 1.5, b, sr), 0.6]);
        });
        let y = sequence(events, at + p.ring * 1.5 + 0.1, sr);
        y = reverb(y, { sr, wet: p.reverb, size: g.room, tail: 1.8 });
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'tap',
      name: 'Button tap',
      group: 'Menus',
      when: 'Every button or icon press.',
      files: ['tap'],
      params: {
        pitchStart: [620, 200, 1600, 10, 'Hz', 'Start tone'],
        pitchEnd: [400, 120, 1200, 10, 'Hz', 'End tone'],
        decay: [18, 5, 60, 1, 'ms', 'Length'],
        volume: [0.3, 0.05, 0.9, 0.01, '', 'Loudness'],
        gameVolume: [0.7, 0, 1, 0.05, '', 'In-game volume'],
      },
      // A soft "pop": a sine falling from pitchStart to pitchEnd.
      render(p, g, x) {
        const sr = x.sr;
        const tau = p.decay / 1000;
        const y = silence(tau * 4, sr);
        let phase = 0;
        for (let i = 0; i < y.length; i++) {
          const t = i / sr;
          const f = p.pitchEnd + (p.pitchStart - p.pitchEnd) * Math.exp(-t / (tau * 0.55));
          phase += (2 * Math.PI * f) / sr;
          y[i] = Math.sin(phase) * Math.exp(-t / tau);
        }
        return finish(y, p.volume, sr);
      },
    },
    {
      key: 'music',
      name: 'Background music',
      group: 'Music',
      when: 'Loops the whole time the app is open (if Music is on). Pauses in the background.',
      files: ['music_loop'],
      loop: true,
      sampleRate: 16000, // nothing audible above 7.5 kHz; keeps the file small
      params: {
        progression: [0, 0, 2, 1, 'choice', 'Chord progression', PROGRESSIONS.map(function (q) { return q.name; })],
        chordSeconds: [8, 4, 14, 0.5, 's', 'Seconds per chord'],
        sections: [3, 1, 4, 1, 'count', 'Sections (more = repeats less often)'],
        padVolume: [0.16, 0, 0.4, 0.01, '', 'Pad level'],
        bellEvery: [3, 0, 8, 0.25, 's', 'Bell every (0 = none)'],
        bellVolume: [0.22, 0, 0.6, 0.01, '', 'Bell level'],
        brightness: [3000, 800, 8000, 50, 'Hz', 'Brightness'],
        reverb: [0.45, 0, 0.85, 0.01, '', 'Echo'],
        seed: [11, 1, 99, 1, '', 'Bell pattern'],
        volume: [0.54, 0.1, 0.9, 0.01, '', 'Loudness'],
        gameVolume: [0.35, 0, 1, 0.05, '', 'In-game volume'],
      },
      // Soft pad chords with sparse random bells, a long reverb, and the tail
      // folded back onto the start so the loop has no seam. Players hear this
      // for whole sessions, so it is a small journey rather than one short
      // loop: home, away (other chords, fewer bells), home again with a quiet
      // high pad and answering bells. Same instruments and level throughout,
      // so no section draws attention to itself.
      render(p, g, x) {
        const sr = x.sr;
        const bar = p.chordSeconds;
        const first = Math.round(p.progression);
        const plan = [
          { shift: 0, bells: 1, air: 0, echo: 0 },
          { shift: 1, bells: 1.4, air: 0, echo: 0.3 },
          { shift: 0, bells: 1.1, air: 0.3, echo: 0.45 },
          { shift: 2, bells: 1.6, air: 0.2, echo: 0.3 },
        ].slice(0, Math.round(p.sections));
        const progs = plan.map(function (s) { return PROGRESSIONS[(first + s.shift) % PROGRESSIONS.length]; });
        const length = progs.reduce(function (sum, q) { return sum + q.chords.length * bar; }, 0);
        const out = silence(length + 8, sr);
        const opts = { attack: Math.min(2.2, bar * 0.3), release: Math.min(2.6, bar * 0.35) };
        const rng = rngFor(p.seed);
        let start = 0;
        let t = 1;
        plan.forEach(function (s, si) {
          progs[si].chords.forEach(function (notes, ci) {
            const at = start + ci * bar;
            notes.forEach(function (m) {
              core.mixInto(out, core.padNote(x.midi(m), bar + 2, sr, opts), at, sr, p.padVolume);
            });
            if (s.air > 0) {
              const top = notes[notes.length - 1] + 12;
              core.mixInto(out, core.padNote(x.midi(top), bar + 2, sr, { attack: bar * 0.45, release: bar * 0.45 }), at, sr, p.padVolume * s.air);
            }
          });
          const end = start + progs[si].chords.length * bar;
          while (p.bellEvery > 0 && t < end && t < length - 1) {
            const degree = 5 + Math.floor(rng() * 8);
            core.mixInto(out, bell(x.hz(degree), 2.5, 0.5, sr), t, sr, p.bellVolume);
            // Sometimes a softer neighbour note answers, like a wind chime.
            if (s.echo > 0 && rng() < s.echo) {
              const next = degree + (degree > 9 ? -2 : 2);
              core.mixInto(out, bell(x.hz(next), 2.5, 0.4, sr), t + 0.55, sr, p.bellVolume * 0.55);
            }
            t += p.bellEvery * s.bells * [0.67, 1, 1.33][Math.floor(rng() * 3)];
          }
          start = end;
        });
        let y = lowpass(out, p.brightness * g.brightness, sr);
        y = reverb(y, { sr, wet: p.reverb, size: 0.9, damp: 0.5, tail: 4 });
        return core.peakNormalize(core.loopFold(y, length, sr), p.volume);
      },
    },
  ];

  // One clear the way the game plays it (lib/audio/sound_service.dart): from
  // three lines up the block lands without its tock and the small sounds step
  // back.
  function clearing(t, lines, combo) {
    const big = lines >= 3;
    const events = big ? [] : [[t, 'place', lines % 3]];
    events.push([t, 'clear', combo, [1, 0.85, 0.25, 0.25, 0.2, 0.2][lines - 1]], [t, 'sweep', 0, big ? 0.5 : 1]);
    if (lines > 1) events.push([t, 'lines', lines - 2]);
    return events;
  }

  return {
    title: 'Blox!',
    subtitle: 'Listen to every sound in the game, move the sliders, and hear the change straight away.',
    // Where render.js writes the files, relative to this config file.
    outDir: '../../assets/sounds',
    sampleRate: 44100,
    // Scale degrees for x.hz(i) and 'note' params: C major pentatonic from C4,
    // so degree 5 is C5. Pentatonic never clashes when sounds overlap.
    scale: { root: 60, steps: core.SCALES.majorPentatonic },
    global: {
      transpose: [0, -7, 7, 1, 'semitones', 'Key (all melodies)'],
      brightness: [1, 0.5, 1.6, 0.05, '×', 'Overall brightness'],
      room: [0.84, 0.6, 0.95, 0.01, '', 'Room size (echo length)'],
    },
    // Played after a "Whole set" slider changes: [key, fileIndex].
    preview: ['clear', 0],
    sounds: sounds,
    // "Try it in context" pads: events are [ms, soundKey, fileIndex, gain?].
    scenarios: [
      { name: 'Place three blocks', desc: 'Pick up, drop, three times', events: [[0, 'pickup'], [180, 'place', 0], [620, 'pickup'], [800, 'place', 1], [1240, 'pickup'], [1420, 'place', 2]] },
      {
        name: 'Combo climb ×1 → ×8',
        desc: 'A clear on every move',
        events: (function () {
          const ev = [];
          for (let k = 0; k < 8; k++) {
            const t = k * 1100;
            ev.push([t, 'place', k % 3], [t, 'clear', k], [t, 'sweep']);
          }
          return ev;
        })(),
      },
      {
        name: 'Clear 1 → 6 lines at once',
        desc: '3 and 4 are the jumps, then even steps',
        events: [0, 1500, 3300, 6000, 9200, 12700].reduce((ev, t, k) => ev.concat(clearing(t, k + 1, 0)), []),
      },
      { name: 'Two lines at once', desc: 'Chime, whoosh and the 2-line sound', events: clearing(0, 2, 0) },
      { name: 'Three lines at once', desc: 'The first big moment', events: clearing(0, 3, 0) },
      { name: 'Four lines at once', desc: 'The double hit', events: clearing(0, 4, 0) },
      { name: 'Four lines on a ×4 combo', desc: 'A big clear in the middle of a combo', events: clearing(0, 4, 3) },
      { name: 'Three lines and a gem', desc: 'The gem rings right after the clear', events: clearing(0, 3, 0).concat([[240, 'coin', 0, 0.55]]) },
      { name: 'Perfect clear', desc: 'The whole board empties', events: [[0, 'place', 1], [0, 'clear', 2, 0.6], [0, 'sweep'], [0, 'perfect']] },
      { name: 'Run out of moves', desc: "Doesn't fit, then no more moves", events: [[0, 'pickup'], [420, 'invalid'], [1150, 'gameover']] },
      { name: 'Revive and carry on', desc: 'After the revive ad', events: [[0, 'revive'], [1700, 'pickup'], [1880, 'place', 0], [2600, 'place', 1], [2600, 'clear', 0], [2600, 'sweep']] },
      { name: 'Rewards', desc: 'Goal done, then a level up', events: [[0, 'coin'], [750, 'coin'], [1700, 'levelup']] },
      { name: 'Menu taps', desc: 'Moving around the menus', events: [[0, 'tap'], [260, 'tap'], [520, 'tap'], [780, 'tap']] },
    ],
  };
});
