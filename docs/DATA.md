# Game statistics: what we collect and how to read it

Blox! sends simple facts about how it is played to **Google Analytics for
Firebase**, and crashes to **Firebase Crashlytics**. Both are free. The code is
in `lib/services/game_stats.dart`.

## The rules it follows

* **Only the game.** Never a name, email, contacts, exact location, typed text
  or anything from other apps.
* **Not for ads.** The advertising ID and ad personalisation are switched off
  for the statistics (AdMob handles its own data and its own consent).
* **First the terms.** A new player sees one screen before anything else: one
  sentence, links to the terms and the privacy policy, *Accept* and *Decline*.
  Without accepting there is no game, and nothing is sent. *Decline* asks once
  more and then closes the app. When the terms change, raise
  `PlayerProfile.termsVersion` and everybody is asked again.
* **Europe is asked separately** (EEA, UK, Switzerland): one friendly question
  after the first game, with an equal Yes and No. Nothing is sent before a yes,
  and closing the question is a no. Google's consent system says who must be
  asked; if it can't, the phone's country and clock decide, on the careful side.
* **Accepting the terms covers the statistics** in most places, so there is no
  switch. It exists only where the player has a say of their own: in Europe and
  on iPhone, under Settings → Terms and privacy. Switching off also resets the
  random number of the installation.
* **No children.** Where the law makes the app store tell the age, nothing is
  counted for players under 13 ([LEGAL.md](LEGAL.md)).
* **It can't hurt the game**: offline or broken, the game doesn't notice.

### Why there still is a switch in some places

* **Europe**: a yes that people need to give to use an app doesn't count, because
  it isn't free ([guidelines 05/2020](https://www.edpb.europa.eu/system/files/documents/files/file1/edpb_guidelines_202005_consent_en.pdf),
  example 1, a photo app). Meta paid €390 million for trying.
* **Apple** wants a yes before usage data is collected, and an easy way to take it
  back ([guideline 5.1.1](https://developer.apple.com/app-store/review/guidelines/#5.1.1)).

Everywhere else the way out is not to play: the terms say so on the first screen,
the privacy policy explains the statistics, and uninstalling ends them. Famous
games open with a pop-up to accept too
([TermsFeed](https://www.termsfeed.com/blog/mobile-game-consent-requirements/)).

India's new data protection law will want a question of its own from **May 2027**,
and treats everyone under 18 as a child. Before then, have the question shown there
too (`GameStats.start`) and get advice about players under 18.

## What is sent

| Event | When | Facts |
|---|---|---|
| `game_start` | a game begins or a saved one goes on | `mode` (classic, journey), `level`, `test` (`usual`, or what is different, such as `mix_big_square=0.6`: [EXPERIMENTS.md](EXPERIMENTS.md)), `saved`, `help` (0 to 2), `skill` (0 new to 100 strong), `pause_s` (seconds since the last game ended), `ad_before` (none, reward, full), `net` (wifi, mobile, other, none), `visit_games` (games in this visit), `games` (since the installation), `day` (days since the first start) |
| `game_end` | lost, won (Journey) or given up | `mode`, `level`, `test`, `how` (lost, won, given_up), `stuck` (lost: the kinds of block that no longer fitted), `fill` (how full the board was, in percent), `score`, `moves`, `seconds` (playing time), `lines`, `best_combo`, `most_lines` (most lines with one block), `big_clears` (3 or more lines), `perfect`, `revived`, `help`, `online` (yes, no, partly), `misses` (drops where the piece didn't fit), `slow_pct` (share of choppy pictures); Classic: `skill`, `challenge` (how hard the last hands were, 0 to 100), `best_before`, `pct_of_best`, `new_best`; Journey: `pct_of_goal`, `stars` |
| `game_blocks` | together with `game_end` | the whole game, block by block: which one came, where it was put and after how many seconds (see "The blocks"); `mode`, `level`, `test`, `how`, `score`, `skill`, `help`, `part` |
| `offer_answer` | the player answers a "watch an ad" offer | `place` (revive, doubleCoins, dailyBonus), `style` (wording), `yes`, `pct` (how close to the best score or the goal) |
| `offer_missed` | the revive offer could not be made | `place`, `why` (`no_ad`: none loaded; `rested`: they usually say no) |
| `free_revive` | the present after a losing streak was offered | `yes` |
| `reward_ad` | a rewarded ad was opened | `place` (also spin, freeCoins), `finished`, `seconds`, `net` |
| `full_ad` | a full-screen ad was shown | `seconds` (until closed), `games` |
| `ad_load` | the result of loading an ad changed | `kind` (reward, full), `result` (ok, no_fill, network, other), `net`, `seconds` |
| `ad_value` | Google says what a shown ad was worth | `kind`, `place`, `value`, `currency`, `precision` |
| `play_report` | first time online on a later day | `games_online`, `games_offline`, `games_partly`, `min_online`, `min_offline`, `days`, `days_offline`, `days_ago`, `habit`, `coins`, `best`, `player_level`, `journey_level`, `streak` |
| `net_change` | internet lost or found while the game is open | `online`, `where`, `last_ad`, `ad_ago_s` |
| `app_left` | the player leaves the app | `where` (home, game, result, name of a pop-up), `visit_s`, `visit_games`, `net`, `last_ad`, `ad_ago_s` |
| `app_back` | the player comes back | `where`, `away_s`, `net` |
| `screen` | a page or pop-up opens | `name` |
| `terms_accepted` | "Accept" was tapped | `version` (of the terms), `seconds` (how long the screen was open) |
| `first_move` | the first block ever placed | `seconds` |
| `daily_reward` | claimed | `day` (1 to 7) |
| `spin` | wheel used | `extra` (1 = by ad) |
| `theme_bought`, `theme_used` | theme unlocked, chosen | `theme`, `coins_left` |
| `setting` | sound, music or vibration switched | `name`, `on` |
| `cloud` | saving progress online | `step`: `ready` (Google had signed the player in already), `asked` (the reminder was shown), `yes`, `no`, `failed`, `loaded` (progress from another phone arrived) |
| `goal_done`, `achievement`, `player_level_up` | reached | `goal`, `id`, `reached` |
| `rating_asked`, `store_opened` | Google's rating window requested, store page opened | `games` |

`yes`, `finished`, `saved`, `extra`, `new_best`: 1 = yes, 0 = no.

**Groups** (user properties) to compare players in any report: `net_habit`
(new, online, mixed, offline), `games_played`, `ads_watched`, `player_skill`,
`test_group` (`usual` or the test the player is in), `theme`, `sound`, `music`,
`vibration`. All broad steps, no exact numbers.

Google adds by itself: a random number per installation, first open, sessions
and their length, app version, phone model, system version, language and country.

## Playing offline

Google ignores events that arrive more than
[72 hours late](https://developers.google.com/analytics/devguides/collection/protocol/ga4/use-cases).
Someone who stays offline for a week would be missing. So the game counts on the
phone and sends one `play_report` the next time it is online.

What the numbers can and can't say:
- **How many play offline:** exact, for everyone who is online now and then.
- **Why:** never certain. A plane, a full data plan and "no ads, please" look
  the same. The best sign is `net_change` with `online` = 0 a few seconds after
  an ad (`ad_ago_s` small), more often than without an ad before it.
- **Blocked ads:** `ad_load` with `result` = network while `net` is wifi or
  mobile. It can also be a very poor connection.
- **Never online again:** can't be seen by anyone.
- **Left at the terms or declined them:** not in the statistics, because nothing
  is sent before a yes. Compare the installs in Play Console with
  `terms_accepted`.
- **People who said no** (Europe, iPhone) are not counted.

Don't punish offline players (no locked modes, no nagging): they still rate the
game and tell friends. Make being online worth it instead.

## What we leave out on purpose

These would break a rule, the promise in the privacy policy or players' trust:
name, email, contacts, exact location, advertising ID in the statistics, other
installed apps, network names, accessibility settings, anything typed, screen
recordings, where the fingers go between two blocks, and anything from people who
said no.

## One-time setup in the console

1. Numbers in reports: Analytics → Admin → **Custom definitions** → Create
   custom dimension (scope: Event) for `mode`, `how`, `place`, `style`, `why`,
   `ad_before`, `yes`, `finished`, `level`, `test`, `stuck`, `net`, `online`, `where`,
   `last_ad`, `result`, `kind`, `name`, `step`. The groups above: as **user** scope. As
   custom **metrics**: `score`, `seconds`, `pct_of_best`, `pct`, `skill`,
   `challenge`, `value`, `games_online`, `games_offline`, `ad_ago_s`,
   `slow_pct`, `fill`. (Not `b01` to `b16`: these are for BigQuery only.) The free limits are 50 dimensions, 50 metrics and 25 groups. They
   count only from the day you add them.
2. Analytics → Admin → **Data retention** → 14 months. The privacy policy
   promises no more than that.
3. Don't switch on **Google signals** or link Google Ads audiences: the privacy
   policy says the statistics are not used for ads.

## Seeing it work

1. Delete the game from the phone, install it again, tap *Accept* and play for a
   minute, online. A new installation sends its first facts within seconds. Later
   the phone collects them and sends them
   [about once an hour](https://firebase.google.com/docs/analytics/debugview).
2. At the same time look at Firebase → *Analytics → Realtime*. It shows only the
   [last 30 minutes](https://support.google.com/analytics/answer/9271392), so it
   often misses what the phone sends an hour later.
3. The Dashboard and all other reports follow after
   [one or two days](https://support.google.com/analytics/answer/11198161).

Nothing there? Then check:

- the project: Project settings → Your apps must list `com.gamemaxxing.blocks`,
- Google Analytics itself: if the Analytics page offers to *enable* it, it is off
  for this project. It is switched on there, or under
  [Project settings → Integrations](https://support.google.com/analytics/answer/9289234).
  Afterwards download `google-services.json` again and build the game with it,
- the phone: an ad blocker, a private DNS, a VPN or a data saver can stop it,
- in Europe: Settings → Terms and privacy in the game, where the switch is.

To watch one phone live in *DebugView* (needs a computer and a cable):

```bash
adb shell setprop debug.firebase.analytics.app com.gamemaxxing.blocks
```

The game's side was checked on 24 December 2026 with version 2.7.0 on an emulated
Android phone. Its log says: nothing before *Accept*, and right after it
`first_open`, `game_start` and `terms_accepted`, with the first try to send them
within seconds.

Version 2.8.0 was checked the same way as an update of 2.7.0: the terms are asked
once more, then `game_start` comes with `test=usual`. Two blocks placed and
*Restart* gave `game_blocks` with `b01=aszpAdf..`, exactly what was on the board.
Without internet the tests stay off and the game plays as usual.

Version 2.9.0 was checked as a new installation. With an Indian time zone: nothing
before *Accept*, then `first_open`, `session_start`, `game_start`,
`terms_accepted` (`version=4`), `first_move` and `pause`, without another question
and without a switch in the settings. With a time zone that could be in Europe and
no answer from Google, nothing is counted until the player has been asked.
Android's own backup held the game's progress and none of Google's numbers.

## The questions it answers

| Question | Look at |
|---|---|
| How many play offline? | Users by `net_habit`; `games_offline` against `games_online` in `play_report` |
| Do they go offline because of ads? | `net_change` with `online` = 0: how many within 30 seconds of an ad (`ad_ago_s`) |
| Do ads make people leave? | `app_left`: `where` and small `ad_ago_s`, by `last_ad` |
| Which place earns most? | `ad_value`: sum of `value` by `place` |
| Is the game choppy on some phones? | `slow_pct` by phone model |
| Do people come back? | Retention report: day 1, day 7 |
| Is it too hard or too easy? | `game_end`: `seconds` and `pct_of_best`; Journey: share of `how` = won per `level` |
| Which offer works? | `offer_answer`: share of `yes` per `place` and `style` |
| When do people say yes? | `offer_answer`: `yes` by `pct` |
| Do ads drive people away? | `game_start`: is there a next game after `ad_before` = full as often as after none? |
| Are we losing ad income? | `offer_missed` with `why` = no_ad |
| Which block ends most games? | `game_end`: `stuck`; more exactly the report in "The blocks" |
| Do they want one more game? | Share of `game_end` followed by a `game_start` with `pause_s` under 900 |
| Is a change good? | A 90/10 test, never a guess: [EXPERIMENTS.md](EXPERIMENTS.md) |

Wait for a few hundred players before changing anything: small numbers mislead.

## The blocks

Since version 2.8.0 every finished game is sent as one line of text (`b01`,
`b02`... of `game_blocks`), three letters for each block. For example `kA4`:

* **`k`**: the block (table below),
* **`A`**: where its top left corner went. The 64 places of the board are
  `A` to `Z`, `a` to `z`, `0` to `9`, `-` and `_`, row by row from the top left,
* **`4`**: seconds of thought (`a` to `z` = 10 to 35 or more).

`k..` is a block that was never placed, `+++` a second chance. From this the
whole game can be played again exactly as it was (checked in
`test/rules_test.dart`), so every question about blocks can still be answered
later. It is about 1 KB for a game.

| Letters | Kind | Letters | Kind |
|---|---|---|---|
| a | `single` | k | `big_square` (3x3) |
| b c | `two` | l m n o | `corner` (3 blocks) |
| d e | `three` | p to u | `l` |
| f g | `four` | v w | `t` |
| h i | `five` | x y | `z` |
| j | `square` (2x2) | | |

Google's normal reports can't read this. **BigQuery** can, Google's database, and
it is free for the start:

1. Firebase console → ⚙ → **Project settings → Integrations → BigQuery → Link**,
   with *Google Analytics* switched on, *Daily*
   ([Google's help](https://support.google.com/firebase/answer/6318765)). Do this
   early: only games from that day on are kept there.
2. A day later open <https://console.cloud.google.com/bigquery>. On the left, in
   your project, is a table collection called `analytics_` and a number.
3. Press **+** for a new query, paste [`tool/sql/blocks.sql`](../tool/sql/blocks.sql),
   put your `analytics_...` name in, press **Run**. It shows how often each kind
   of block comes, how many games it ends and how long people think about it.
4. [`tool/sql/games.sql`](../tool/sql/games.sql) gives the games themselves, with
   numbered players and no IDs. **Save results** as CSV and send it to Claude: the
   simulated players can then learn from how real people play, and ideas can be
   tried on them before any real player gets them.

Without a payment card it keeps the last
[60 days and 10 GB in all](https://docs.cloud.google.com/bigquery/docs/sandbox).
A few thousand players a day fill that within months. Then add a card (Google
charges a little for what goes beyond the free part) or ask Claude to keep less.
With a card nothing is deleted by itself any more: open the details of
`analytics_...`, and set the *default table expiration* to 400 days. The privacy
policy promises that nothing is kept longer than 14 months.

## The settings file

`android/app/google-services.json` links the game to your Firebase project. It
isn't a secret, but it isn't in the repository either. Get it again at any time:
Firebase console → Project settings → Your apps → google-services.json. Without
it the game builds and runs, and sends nothing. `tool/preflight.py` checks it.
