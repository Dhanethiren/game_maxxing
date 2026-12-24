# Difficulty and ads: what block games do, and what fits Blox!

Research notes, December 2026. Sections 1 to 4 are what others do; section 5 is
what Blox! does since version 2.4.0.

**How sure is it?** Each finding is marked:
- **Shown**: visible in code or said by the studio itself
- **Claimed**: one author's reading, not confirmed by others
- **Study**: scientific paper. For the papers below only the abstract or
  extracts could be read, not the full text.

## 1. Block Blast

The main source is a teardown of the Android (10.8.2) and iPhone (7.4.9) apps
by Ayo Omolewa ([write-up][ayo]). A second developer checked the video version
frame by frame ([fact-check][acid]) and calls the code "very likely genuine",
but nobody has published a full independent repeat. Several outlets asked
Hungry Studio for a comment and report no answer ([Mobilegamer][mg1]).

### What the studio says itself
- The block algorithm has **almost 100 sub-rules**, runs live and makes a
  personal experience ([interview, Chinese][qq]).
- It adapts to casual players and to high-score hunters (same interview).
- Over 50 A/B tests a week, about **97% fail** ([Mobilegamer][mg2]).
- Main measures: **retention and play time**. It says it is careful about how
  often and when ads appear (interview).

### Rules that make the game harder (teardown)

| Rule | When it acts | What it does |
|---|---|---|
| Expensive ad | last 3 rewarded ads watched to the end **and** loaded ad worth at least 3.5x the last one **and** score past the old best by 1,000 (500 or 750 in other versions) | deals an impossible hand, once; again only after a revive |
| Past the record | score more than 10% over the best | 20% chance per deal of an impossible hand |
| Boost, then kill | after a big clear, once the game has lasted about as long as the player's usual game; only players rated "not sensitive" to it | impossible hand a few deals later |
| Timing test | never, or from 4, 6, 10, about 17 or 30 minutes | measures how many revive offers are accepted **and** whether a new game starts within 15 minutes |
| Fast player | under 4.2 s per hand and past 93% of the best | harder pieces |
| Level mode | a model picks the part of the level | impossible hand in that part |

The "impossible hand": two pieces fit, the third cannot be placed in any order.
The player thinks it was their own mistake.

### Rules that make it easier or kinder (teardown)

| Rule | What it does |
|---|---|
| Losing streak | easier pieces after two games below the record |
| "Maturity" score (habit + skill + ad history) | swaps hard hands for easy ones while the score is low |
| Likely to leave tomorrow | the revive is **free, without an ad**, once a day |
| Low ad value | no full-screen ad when it would pay almost nothing |
| Extra revive | when rewarded ads pay at least 2x more than full-screen ads |

A model on the phone also guesses each player's ad value from first score, ad
prices, phone and country.

### What is not known
- How often players really meet the impossible hands.
- Whether these rules earn more in the long run. The teardown shows tests, not
  their results.
- The same fact-check says the fortune comes from installs and retention: about
  **1 to 3 cents per player per day** (estimate). "The kill switch is the
  garnish, not the meal."

## 2. Other games

- **Woodoku, Blockudoku:** players suspect rising difficulty in reviews. No
  proof and no word from the makers was found.
- **Candy Crush:** the same teardown author claims it gets easier when a player
  falls behind and harder when they play too well ([Mobilegamer][mg1]).

## 3. Studies

| Study | Finding | Meaning for us |
|---|---|---|
| Chang, Lei, Wan, Huang 2026, two field experiments with Tencent ([abstract][ssrn]) | Difficulty adapted to each player: **+19% and +14% rewarded-ad views** over time, with better engagement and retention. Pushing for ads right now can frustrate players and hurt retention. | Personal difficulty can work, if the goal is the player's whole lifetime and not the next ad. |
| The Monetization Agent, AAMAS 2026 ([paper][acm]) | Harder for players open to ads, protected from spikes for players who get frustrated or dislike ads. | Protecting players is half of the method. |
| Deng 2022, US puzzle game ([dissertation][uw]) | Players watch more reward ads when puzzles are harder. | A link in data, not proof of cause. |
| Ascarza, Netzer, Runge 2025, field experiment ([paper][asc]) | Easier game for players about to leave: fewer purchases in that round, but more engagement, retention and spending later. | Help struggling players. We already do. |

None of them tests impossible hands.

## 4. Risks of copying the hard part

- **Stores:** Google Play wants functionality to be "reasonably clear to users"
  and bans "hidden, dormant, or undocumented features" ([policy][play]). It has
  no rule that names difficulty, and no penalty against Block Blast was found.
  For a new, small app a removal would be the end; for them it is a bad week.
- **Trust:** the video had over 15 million views by the author's count. "Rigged"
  is now what players look for in block games.
- **Our own promise:** we say the dealer is fair (`docs/PLAY_STORE.md`).
- **Data:** the price model needs millions of players. The fact-check calls one
  trained on 5,000 players "noise".
- **Audience:** 13 and up, so also minors.

## 5. What Blox! does (since 2.4.0)

The line: **difficulty follows how you play. Ads follow what you like.** The two
never talk to each other, and no hand is ever impossible on purpose.

### Difficulty in Classic (`lib/game/dealer.dart`)
1. **Easy start:** the first hands have more small pieces than before.
2. **Slow rise** with the score: bigger pieces, less help, up to a limit.
3. **Waves:** about five harder hands, then about four easier ones.
4. **Own level:** strong players rise faster and further than new ones. The
   level comes from the usual score (the last few games count most), so one
   lucky game changes little.
5. **Fair hands:** all three pieces can be placed in some order. If no such
   hand is found after a long search, at least one piece fits.
6. **Help** after two poor games in a row. "Poor" is now under half of the
   *usual* score. It was half of the *best* score, which turned most games
   after a lucky one into "poor" ones.

Journey keeps its even mix, because there the levels get harder. It also gets
the fair hands.

### Revives
1. **Always offered** near or past the best score and after 5 minutes of play.
   Near the best it says how many points are missing.
2. **Free revive**, no ad: after three poor games in a row, once a day.
3. **Test: a second revive** in a game that beat the best score. Half of the
   players get it (`group` = 1), drawn at random.

### Simulated players
Games per player: 450 weak, 300 average, 70 strong (`test/difficulty_test.dart`,
more games with `--dart-define=GAMES=5`). Moves are short / middle / long games
(10th, 50th and 90th percentile).

| Player | Moves before | Moves now | Hands that could be finished |
|---|---|---|---|
| Weak (often careless) | 17 / 35 / 82 | 23 / 56 / 113 | 100% |
| Average | 34 / 113 / 293 | 65 / 110 / 179 | 100% |
| Strong | 134 / 626 / over 1500 | 89 / 179 / 329 | 100% |
| Nearly perfect | still going after 1500 | 206 / 500 / 971 | 100% |

"Before" and the last row are smaller samples (11 to 300 games).

Journey with 60 games per level: about the same up to level 10. The average
player wins level 55 in 47% of tries (28% before).

What the simulation can't show: how it *feels*, and whether people stay longer.
One thing did not get better: once a player has a lucky best score, few games
come near it (for the average player about 1 in 18, before 1 in 8), because
very long games are rarer now.

### After launch
- Judge the second revive by **two** numbers: revives accepted, and new games
  started within 15 minutes (`docs/DATA.md`). Keep it only if both hold.
- Tune the numbers at the top of `Dealer` with real games. Day-7 retention must
  not fall.

[ayo]: https://ayoships.com/breakdowns/block-blast
[acid]: https://acidalchamy.com/blog/block-blast-ad-harvest-fact-check
[mg1]: https://mobilegamer.biz/this-creator-says-he-decompiled-block-blast-candy-crush-and-subway-surfers-to-reveal-their-monetisation-secrets/
[mg2]: https://mobilegamer.biz/block-blast-maker-hungry-studio-a-b-tested-its-way-to-the-top-of-the-charts/
[qq]: https://news.qq.com/rain/a/20250721A0AF8R00
[ssrn]: https://papers.ssrn.com/sol3/papers.cfm?abstract_id=6137709
[acm]: https://dl.acm.org/doi/pdf/10.65109/WOQF1299
[uw]: https://digital.lib.washington.edu/server/api/core/bitstreams/2f75bd85-60fe-4e25-b484-995a658bac2c/content
[asc]: https://www.evaascarza.com/Ascarza_Netzer_Runge_IJRM25.pdf
[play]: https://support.google.com/googleplay/android-developer/answer/17006354?hl=en
