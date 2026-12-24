# Game statistics: what we collect and how to read it

Blox! sends simple facts about how it is played to **Google Analytics for
Firebase**, and crashes to **Firebase Crashlytics**. Both are free. The code is
in `lib/services/game_stats.dart`.

## The rules it follows

* **Only the game.** Never a name, email, contacts, exact location, typed text
  or anything from other apps.
* **Not for ads.** The advertising ID and ad personalisation are switched off
  for the statistics (AdMob handles its own data and its own consent).
* **Europe is asked first** (EEA, UK, Switzerland): one friendly question after
  the first game, with an equal Yes and No. Nothing is sent before a yes, and
  closing the question is a no. Google's consent system says who must be asked;
  if it can't, the phone's country and clock decide, on the careful side.
* **Everyone can switch it off**: Settings → Privacy. That also resets the
  random number of the installation.
* **It can't hurt the game**: offline or broken, the game doesn't notice.

India's new data protection law will also want consent from **May 2027**, and
treats everyone under 18 as a child. Before then, have the question shown there
too (`GameStats.start`) and get advice about players under 18.

## What is sent

| Event | When | Facts |
|---|---|---|
| `game_start` | a game begins or a saved one goes on | `mode` (classic, journey), `level`, `saved`, `help` (0 to 2), `skill` (0 new to 100 strong), `group` (0 or 1, see below), `pause_s` (seconds since the last game ended), `ad_before` (none, reward, full) |
| `game_end` | lost, won (Journey) or given up | `mode`, `level`, `how` (lost, won, given_up), `score`, `moves`, `seconds` (playing time), `lines`, `best_combo`, `most_lines` (most lines with one block), `big_clears` (3 or more lines), `perfect`, `revived`, `help`, `group`; Classic: `skill`, `challenge` (how hard the last hands were, 0 to 100), `best_before`, `pct_of_best`, `new_best`; Journey: `pct_of_goal`, `stars` |
| `offer_answer` | the player answers a "watch an ad" offer | `place` (revive, doubleCoins, dailyBonus), `style` (wording), `yes`, `pct` (how close to the best score or the goal) |
| `offer_missed` | the revive offer could not be made | `place`, `why` (`no_ad`: none loaded; `rested`: they usually say no) |
| `free_revive` | the present after a losing streak was offered | `yes` |
| `reward_ad` | a rewarded ad was opened | `place` (also spin, freeCoins), `finished` |
| `full_ad` | a full-screen ad was shown | `games` (games played so far) |
| `daily_reward` | claimed | `day` (1 to 7) |
| `spin` | wheel used | `extra` (1 = by ad) |
| `theme_bought` | theme unlocked with coins | `theme` |

`yes`, `finished`, `saved`, `extra`, `new_best`: 1 = yes, 0 = no.

Google adds by itself: a random number per installation, first open, sessions
and their length, app version, phone model, system version, language and country.

## One-time setup in the console

1. Numbers in reports: Analytics → Admin → **Custom definitions** → Create
   custom dimension (scope: Event) for `mode`, `how`, `place`, `style`, `why`,
   `ad_before`, `yes`, `finished`, `level`, `group`. As custom **metrics**: `score`,
   `seconds`, `pct_of_best`, `pct`, `skill`, `challenge`. They count only from the day you add them.
2. Analytics → Admin → **Data retention** → 14 months. The privacy policy
   promises no more than that.
3. Don't switch on **Google signals** or link Google Ads audiences: the privacy
   policy says the statistics are not used for ads.

## Seeing it work

Play a game with the new version; events appear in *Analytics → Realtime* within
minutes and in the normal reports after about a day. To watch one phone live in
*DebugView*:

```bash
adb shell setprop debug.firebase.analytics.app com.gamemaxxing.blocks
```

## The questions it answers

| Question | Look at |
|---|---|
| Do people come back? | Retention report: day 1, day 7 |
| Is it too hard or too easy? | `game_end`: `seconds` and `pct_of_best`; Journey: share of `how` = won per `level` |
| Which offer works? | `offer_answer`: share of `yes` per `place` and `style` |
| When do people say yes? | `offer_answer`: `yes` by `pct` |
| Do ads drive people away? | `game_start`: is there a next game after `ad_before` = full as often as after none? |
| Are we losing ad income? | `offer_missed` with `why` = no_ad |
| Is the second revive good? | Compare `group` 0 and 1: share of `yes` for `place` = revive, **and** share of `game_end` followed by a `game_start` with `pause_s` under 900. Keep it only if the second one doesn't fall |

Wait for a few hundred players before changing anything: small numbers mislead.

## The settings file

`android/app/google-services.json` links the game to your Firebase project. It
isn't a secret, but it isn't in the repository either. Get it again at any time:
Firebase console → Project settings → Your apps → google-services.json. Without
it the game builds and runs, and sends nothing. `tool/preflight.py` checks it.
