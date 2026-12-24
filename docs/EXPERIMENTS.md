# Making the game better with data: the 90/10 plan

Nine of ten players play the usual game. One of ten tries **one small change**.
What makes people come back stays, everything else goes. Then comes the next
change. This is how the big puzzle games are made: the makers of Block Blast say
that they run over 50 tests a week and that about 97% of them fail
([interview](https://mobilegamer.biz/block-blast-maker-hungry-studio-a-b-tested-its-way-to-the-top-of-the-charts/)).
So a test without a success is normal, and the reason to test on 10% first.

The tool is **Firebase A/B Testing**. It is free, and most tests need no new
version of the app.

## The loop

1. **Look** at the numbers: what annoys people, where do they stop?
   ([DATA.md](DATA.md), "The questions it answers" and "The blocks")
2. **One idea**, one number, one reason.
3. **Dry run** with simulated players (ask Claude). A change that they hardly
   notice is not worth a test, and one that spoils the game never reaches people.
4. **Test on 10%** for at least 4 weeks.
5. **Decide** with the rule below, not by feeling.
6. **Grow**: everybody gets it, except 10% who keep the old game for 4 to 8 more
   weeks. If the others still come back more often then, it really is better.
7. The new number becomes the usual one in the next version. Start again.

One test at a time. Two at once only when there are more than 100,000 players.

## Who is in the 10%

**Chance decides who, data decides what kind of player.**

* Firebase draws the 10% by lot, and they stay in the group for the whole test.
  Don't choose them by how they play: people who play a lot come back more often
  anyway, so every change would look good, also a bad one.
* A test can be for one kind of player only, such as strong ones. Then the 10%
  are drawn from these. The groups the game knows: `player_skill` (new, low,
  middle, high), `games_played`, `ads_watched`, `net_habit`.
* Nobody notices anything, and nobody is asked. The privacy policy says that
  there are such tests. People who switched the statistics off always play the
  usual game.

## What counts as a good reaction

| | Measure (its name in Firebase) | Why |
|---|---|---|
| **Decides** | `Retention (15+ days)`: comes back after 15 days or more | This is the long-term goal |
| Tells it sooner | `Retention (2-3 days)`, `Retention (8-14 days)` | First signs |
| Must not get worse | `Estimated AdMob revenue`, `reward_ad` (ads watched by choice), `Crash-free users` | A change must pay its way |

"They play longer today" doesn't decide. New things are often interesting just
because they are new, and that wears off
([Microsoft study](https://arxiv.org/abs/2102.12893)). It also works the other
way round: Google halved the ads in its search on phones after long tests, because
it was better for people **and** for the business in the long run
([paper](https://research.google/pubs/focus-on-the-long-term-its-better-for-users-and-business/)).

### The rule (before you look at any result)

* **Stop at once** if the new group crashes more, or clearly fewer of them come
  back after 2 to 3 days.
* **It has won** if, after 4 weeks or more, clearly more come back after 15 days
  and nothing in the last row is clearly worse. "Clearly" is what Firebase calls
  it: the leader of the test, not a small lead.
* **Everything else is a no**, also "a bit better, perhaps". Keep the usual game.
* Don't end a test early because it looks good. Early numbers jump up and down.

## How many players it takes

Say 10 of 100 new players come back. To be sure that a change made it more:

| Comes back | 90/10 | half and half |
|---|---|---|
| 10% → 15% | 4,300 players | 1,400 |
| 10% → 13% | 10,700 | 3,500 |
| 10% → 12% | 22,700 | 7,700 |
| 10% → 11% | 84,700 | 29,500 |

(New players during the test, 95% sure, finds a real change 8 times out of 10.)

* **Before about 1,500 new players a month:** no tests, they would only tell
  stories. Use the closed test and ask people, look at "The blocks", and let the
  simulated players try ideas.
* **Up to about 10,000 a month:** half and half, and only bold changes.
* **More:** 90/10.

## What can be tested

Every number has limits in the game itself. A value outside, or a typing mistake,
is not used, and shows up in the statistics as `wrong`. Simulated players played
all blocks and difficulty numbers at both ends: every hand could still be
finished, and with one number changed a middling game stayed between 47 and 71
moves for careless players (usual: 62) and between 89 and 125 for average ones
(usual: 107). Strong players' games changed more: 125 to 428 moves (usual: 194,
only 16 games each, so roughly). With everything at its hardest at once, games of
careless and average players got about half as long.

| Name | Usual | Limits | What it does |
|---|---|---|---|
| `mix_single`, `mix_two`, `mix_three`, `mix_four`, `mix_square`, `mix_corner`, `mix_l`, `mix_t` | 1 | 0.4 to 2 | How often this kind of block comes: 0.5 half as often, 2 twice as often |
| `mix_five`, `mix_big_square`, `mix_z` | 1 | 0 to 2 | The same; 0 = never |
| `line_help` | 0.45 | 0.3 to 0.8 | How often one block can finish a line at once |
| `hard_start` | 0.15 | 0 to 0.3 | How hard Classic begins |
| `hard_new`, `hard_strong` | 0.6, 1 | 0.45 to 0.7, 0.8 to 1 | How hard it gets for new and for strong players |
| `hard_points_new`, `hard_points_strong` | 1500, 700 | 1000 to 3000, 500 to 1500 | After how many points: more = slower |
| `wave_size`, `wave_hands` | 0.12, 9 | 0 to 0.2, 5 to 18 | Harder stretches and rests: how strong, how long |
| `help_step` | 0.15 | 0.1 to 0.3 | How much easier it gets after poor games |
| `hard_journey` | 0.5 | 0.35 to 0.6 | The blocks in Journey: a simulated average player won level 55 in 58% of the tries at 0.35, 45% at 0.5 and 26% at 0.6 |
| `second_revive` | 0 | 0 or 1 | A second "watch an ad to continue" in a game that beat the best score |
| `revive_rows` | 3 | 3 to 5 | Rows cleared when a game goes on |
| `gift_after` | 3 | 2 to 4 | Poor games in a row before a revive is a present |
| `ads_first_games` | 3 | 3 to 20 | Games without full-screen ads for new players |
| `ads_games_between` | 3 | 2 to 8 | Games between two full-screen ads |
| `ads_minutes_between` | 3 | 2 to 10 | Minutes between them |
| `ads_per_visit` | 4 | 0 to 5 | Most of them in one visit; 0 = no full-screen ads at all |

What no test can touch: a hand that can't be finished is never dealt on purpose,
difficulty never depends on ads (so never put both in one test), no ad during a
game, and none right after one the player chose to watch.

A change counts from the next game on, never in the middle of one.

## Starting a test (about 10 minutes)

Needs version 2.8.0 or newer on the phones. Once before the first test: link
AdMob with Firebase (AdMob → Apps → App settings), so that Firebase sees the ad
income.

1. Firebase console → **DevOps & Engagement → Remote Config → Create
   configuration** (later: *Add parameter*). Name: exactly one from the table, for
   example `mix_big_square`. Type: *Number*. Default: **Use in-app default**.
   Save, then **Publish**. This changes nothing yet.
2. **DevOps & Engagement → A/B Testing → Create experiment → Remote Config**.
3. Name it after the idea: "Fewer 3x3 blocks".
4. **Targeting**: your app, and *Version* 2.8.0 or newer. For one kind of player
   add *User property*, such as `player_skill` = high. **Exposure: 100%**.
   *Activation event*: `game_start`.
5. **Goals**: `Retention (15+ days)` as the primary one. Add `Retention (2-3
   days)`, `Retention (8-14 days)`, `Estimated AdMob revenue`, `reward_ad` and
   `Crash-free users`: five are allowed.
6. **Variants**: choose the parameter. *Baseline*: in-app default. *Variant A*:
   the new number. Open the **weights**: Baseline **9**, Variant A **1**. That is
   the 90/10. It can't be changed later.
7. **Review → Start**. Phones ask for tests when the game is opened, at most every
   6 hours. Stopping reaches them the same way.

Look once a week. Firebase counts for 90 days at most.

**After a win:** in the test choose *Roll out variant*. Then start a second test
with the same number the other way round: Baseline = the new number, Variant A =
the old one, weights 9 and 1, for 4 to 8 weeks. Then tell Claude to make it the
usual number.

Menus move now and then. If something looks different, send a screenshot.

## The first tests, in this order

| | Change | Idea | Dry run with simulated players |
|---|---|---|---|
| 1 | `mix_big_square` 0.6 | The 3x3 block ends far more games than any other. Fewer of them, less frustration. | For an average player it was left over in 22% of the lost games instead of 34%; games about as long |
| 2 | `hard_points_new` 2200 | A slower rise for newcomers, who decide in the first days whether they stay | Middling games of an average player 137 moves instead of 113 |
| 3 | `ads_first_games` 6 | Less advertising in the first days, more people who stay. Costs a little ad income at first. | Not needed |
| 4 | `second_revive` 1 | One more chance in the best game ever, when people want it most | Not needed |

`line_help` 0.6 looked good on paper and failed the dry run: a line was possible
at once in 72% of the hands instead of 70%. Nobody would notice.

## Reading the results by hand

Firebase compares the groups for you. If you do it yourself, never compare by the
field `test` alone: someone who leaves after the very first game has never got a
change, so the usual group always looks worse than it is. Compare by the user
property `firebase_exp_...` that Firebase sets for each test.
