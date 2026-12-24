# Blox! sound pack

All 26 audio files live in `assets/sounds/`. Every one is synthesised from
scratch by our own engine (`tool/sound/synth_core.js`). How each sound is
made is described in `tool/sound/sounds.config.js`, so the sounds are
original and royalty-free.

## Tweak them by ear: the Sound Studio

The easiest way to change sounds is the **Sound Studio** page
(https://claude.ai/artifact/GNfJrf6d4XQab2hjd22jnh). It lets you:
- play every sound,
- move plain-language sliders (tone, length, echo, loudness, in-game
  volume…) and hear the change straight away,
- hear sounds in context: a ×1→×8 combo, clearing 1 → 6 lines at once, a
  perfect clear or running out of moves, optionally over the music,
- press **Save for Claude**, then tell Claude "apply my sound settings".

The page and the game share one engine, so the game gets exactly what you
heard. To rebuild the files yourself (needs Node.js):

```bash
node tool/sound/render.js
```

That uses the current design in `tool/sound/settings.json`. To apply
settings saved from the studio, add `--settings my-settings.json`.
`render.js` writes every `.wav`, `assets/sounds/mix.json` (the in-game
volume of each file, read by the game) and `tool/sound/settings.json`.

Check the files (headroom, late starts, loop seam, balance):

```bash
node tool/sound/analyze.js assets/sounds --config tool/sound/sounds.config.js
```

Rebuild the studio page after changing `sounds.config.js`:

```bash
node tool/sound/build_studio.js --out studio.html
```

## When each sound plays

"Game volume" is the multiplier the app applies on top of the file's own
loudness (`lib/audio/sound_service.dart`). 1.0 means the file plays as is.

| # | File | Length | Plays when… (exact trigger) | Game volume |
|---|---|---|---|---|
| 1 | `place_0.wav`, `place_1.wav`, `place_2.wav` | 0.8 s | **A block lands on the board.** One of the three is picked at random each time (same "wooden tock", pitch ±4%) so repeated placing never sounds mechanical. | 1.0 |
| 2 | `pickup.wav` | 0.05 s | **Your finger touches a piece in the tray** (start of a drag). Also the **tick each time a segment passes the pointer on the Daily Spin wheel**. | 0.5 |
| 3 | `invalid.wav` | 0.14 s | **You release a piece over the board where it doesn't fit**, and it goes back to the tray. | 0.6 |
| 4 | `clear_1.wav` … `clear_8.wav` | ~1.8 s | **One or more lines clear.** The number is the **combo level**: `clear_1` for a first clear, `clear_2` when you clear again within 3 moves, and so on up to `clear_8` (higher combos stay on 8). Each step is a 3-note chime one scale step higher, so the pitch climbs as the combo builds. Under bigger moments it plays a little softer so the bigger sound leads: ×0.85 for 2–3 lines, ×0.7 for 4, ×0.6 for 5–6 lines or a perfect clear. | 1.0 |
| 5 | `sweep.wav` | 1.0 s | **Every line clear**, together with `clear_N`. It's the soft "whoosh" that follows the band of light sweeping along the cleared row or column. | 0.7 |
| 6 | `lines_2.wav` … `lines_6.wav` | 1.6–3.3 s | **One block clears 2 or more lines at once**, on top of `clear_N` and `sweep`. The number is **how many lines**: every extra line plays a bigger sound (6 is the most one block can clear). Not played on a perfect clear, which has its own sound. | 0.85 |
| 7 | `perfect.wav` | 3.1 s | **The whole board is emptied** ("Perfect Clear!"), on top of the chime and sweep. Also **when a Journey level is completed**, a quarter of a second after the last clear has had its moment. | 1.0 |
| 8 | `gameover.wav` | 2.6 s | **No more moves**: none of your pieces fit. It waits until a clear on that last move has had its moment, then plays as the board fades to grey and the "No more moves" banner appears. | 1.0 |
| 9 | `revive.wav` | 1.6 s | **You revive after watching the ad**: the fullest rows clear and play resumes. | 1.0 |
| 10 | `coin.wav` | 1.1 s | Small rewards:<br>• a **daily goal completes** (once per goal, with the pop-up)<br>• a **gem is collected** in Journey (0.24 s after the clear, at ×0.55)<br>• **coins are doubled** after the ad on the game-over screen<br>• **free coins** arrive in Themes<br>• a **Daily Spin prize under 100 coins** | 0.8 |
| 11 | `levelup.wav` | 2.5 s | Big rewards:<br>• your **player level goes up** (0.9 s after the game-over panel appears)<br>• a **Journey level is completed** (0.9 s after `perfect`, as the stars pop in)<br>• the **daily reward is claimed**<br>• a **theme is bought**<br>• a **Daily Spin prize of 100+ coins** | 1.0 |
| 12 | `tap.wav` | 0.07 s | **Any button or icon is pressed** (menus, dialogs, settings toggles). | 0.7 |
| 13 | `music_loop.wav` | 96.0 s | **Background music.** Starts once the app has loaded (if Music is on), **loops seamlessly every 96 s**, pauses when the app goes to the background and during ads, and resumes afterwards. It stays silent while the player listens to their own music or is on the phone (Android). It can be switched off in Settings or the Pause menu. | 0.35 |

### Where the sound comes out

The phone treats it as the sound of a **game** (`AudioplayersSoundService.phone`):

- it follows the media volume, like other games, music and videos,
- with headphones, on cable or Bluetooth, it is only on the headphones,
- on Android it also plays while the phone is on vibrate, unless the media volume
  is at zero; on iPhone the mute switch silences it.

Up to version 2.8.0 it was sent as a *ringtone*. Android plays those on the phone
and on Bluetooth headphones at the same time, so that nobody misses a call.

### How a clear grows with the number of lines

The sound grows evenly: every extra line adds one layer and the same 1.5 dB
("Louder per extra line" in the studio). Six lines are the most one block can
clear. The combo chime climbs just as evenly from ×1 to ×8.

| Lines at once | What you hear | On screen and in the hand |
|---|---|---|
| 1 | chime (combo pitch) + whoosh | light runs along the line; a medium buzz |
| 2 | + two bright strikes and a rising sparkle (`lines_2`) | "Great!" |
| 3 | + three climbing strikes, a low bloom and a held chord (`lines_3`) | one strong buzz; a wave of light runs from the piece over the board, and the blocks shrink and float away behind it: "Excellent!" |
| 4 | + a run up the scale into a wider chord, a deeper impact, a falling sparkle (`lines_4`) | the same wave, a little longer: "Amazing!" |
| 5 | + a longer run, an air swell and a soft pad under the chord (`lines_5`) | "Incredible!" |
| 6 | + a three-octave run, a minor-to-major lift, the biggest chord (`lines_6`) | "Legendary!" |

These are the sounds of version 2.1. Versions 2.2.0 and 2.2.1 tried a big jump
at 3 and 4 lines; the owner preferred the even steps.

### Order of sounds in one big move (example)

The player drops a piece that clears 3 lines while on a ×3 combo and collects
a gem:

1. `place`, `lines_3`, `clear_3` (×0.85) and `sweep`: same moment
2. `coin` for the gem (0.24 s later, ×0.55)
3. everything that follows a clear waits until the wave is through, 0.9 s
   after the block landed (0.45 s for 1 or 2 lines): `levelup` for a new best
   score, `coin` for a finished goal, `gameover` or a finished level

If the move emptied the board, `perfect` plays instead of `lines_3`.

`test/sound_mix_test.dart` mixes every combination of lines, combo, landing
sound, gem and what may follow, exactly as the game plays them. None goes
over full volume, so nothing crackles.

## What's inside each sound

All melodic sounds use the **C major pentatonic** scale (C D E G A), so any
overlap sounds consonant.

- **place**: a soft wooden or clay "tock" around E4 (330 Hz) with a tiny
  pitch drop at the hit and a short reverb.
- **pickup**: a barely-there 1.4 kHz tick.
- **invalid**: a soft low bump around 150 Hz. Deliberately not a buzzer.
- **clear_N**: 3 bell notes 55 ms apart, starting at C5 and moving up one
  pentatonic step per level, plus a quiet octave-down body note and reverb.
- **sweep**: band-passed noise (450 to 2600 Hz) with a gentle swell.
- **lines_N**: built in layers around C6. Each size keeps the layers of the
  one below and adds more: strikes, a low "bloom" with harmonics (so phone
  speakers can play it), a held chord, a run up the scale, an air swell, a
  soft pad and a sparkle that grows from 7 to 16 notes.
- **perfect**: a 10-note run up the scale (45 ms apart) into a held
  4-note chord.
- **gameover**: 3 descending low-passed bells, A, G then E. Calm, not sad.
- **revive**: a rising 5-note shimmer.
- **coin**: two bright bell taps, G6 then C7.
- **levelup**: a C–E–G–C arpeggio into a chord.
- **tap**: a soft "pop" (620 Hz falling to 400 Hz).
- **music_loop**: soft pad chords, 8 s each, plus sparse bells every 2 to
  5 s and a long reverb, in 3 sections so it doesn't tire in long sessions. The tail is folded back onto the start so the loop
  has no seam.

  | Time | Chord |
  |---|---|
  | 0–8 s | Cmaj9 |
  | 8–16 s | Am9 |
  | 16–24 s | Fmaj9 |
  | 24–32 s | G6/9sus |
  | 32–64 s | away: F, G, Em, Am, with fewer bells |
  | 64–96 s | home again: the first 4 chords, a quiet high pad, answering bells |

## Sending tweaked files back

The Sound Studio is the easier route. If you edit files by hand instead,
keep these rules so they drop straight into the game:

1. **Same file names.** The game finds sounds by name.
2. **Format: WAV, 16-bit PCM, mono.** 44,100 Hz for effects. The music may
   stay at 16,000 Hz (nothing in it is audible above 7.5 kHz) or go higher
   (which makes the file bigger).
3. **Leave headroom**: peaks no higher than about −1 dBFS (0.9). Effects
   overlap, so loud files will clip together.
4. **Keep short sounds short.** `pickup`, `tap` and `invalid` play on every
   touch. Keep them under about 0.2 s and quiet.
5. **`clear_1` to `clear_8` must keep rising in pitch**: that rise is the
   combo reward. Likewise `lines_2` to `lines_6` must keep growing.
6. **The music must loop**: the end must flow into the start with no click
   or gap.
7. Note that re-running `tool/sound/render.js` overwrites hand-edited files.

## Good news waits its turn

`levelup` also plays once when a Classic score passes the player's old best,
right after the clear that did it has had its moment, and 0.9 s after the
result panel opens when the game ended with a new best.
