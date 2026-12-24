# Terms, privacy policy and the law

What the two documents protect us from, what in the game has to stay true so
that they hold, and what a lawyer should still look at. Researched in December
2026. **This is not legal advice, and no text makes an app safe from every
claim.** Let a lawyer read `TERMS.md` and `PRIVACY.md` once before the launch.

## What went wrong elsewhere, and what we do

| What happened | What it means | In Blox! |
|---|---|---|
| **Huuuge** (casino game) lost its terms in court in 2019: they were only in a menu, and nobody had to agree to them ([Proskauer](https://www.proskauer.com/blog/ninth-circuit-decision-has-significant-implications-for-terms-and-conditions-in-smartphone-apps)). | Terms protect only those who show them. | *Accept* before the first game, both documents linked right there, `termsVersion` and `terms_accepted` prove which text it was. Terms 1. |
| **Sears** explained its tracking only deep inside a long licence agreement. The FTC called that deceptive, although it was written there ([FTC, 2009](https://search.ftc.gov/news-events/news/press-releases/2009/06/sears-settles-ftc-charges-regarding-tracking-software)). | Hiding something in a long text does not protect, it is the offence. | Long, but complete. Data has its own sections with plain headings: Terms 7 and the privacy policy. |
| **Meta** paid €390 million in 2023 because the consent was a part of its terms ([Law Society](https://www.lawsociety.ie/gazette/top-stories/2023/january/meta-fined-390-million-over-gdpr-breaches/)). **Voodoo**, a maker of mobile games, paid €3 million because it tracked players without a yes ([CNIL](https://cnil.fr/en/node/8705)). | In Europe accepting the terms is not a yes to statistics or personalised ads. | Asked separately there, with an equal No, and a switch to change it. Google's own form for the ads. |
| **WhatsApp**: a fine of ₹213 crore in India for "take it or leave it" terms ([Bar & Bench](https://www.barandbench.com/news/litigation/meta-moves-supreme-court-against-nclat-verdict-upholding-ccis-213-crore-penalty-over-whatsapp-privacy-policy)). | India looks at this too, and its data law wants a question of its own from May 2027. | To do before then (see below). |
| **Jam City** paid $1.4 million in November 2025: no way out of ad tracking inside the games, and data of players aged 13 to 16 sold ([California](https://www.oag.ca.gov/news/press-releases/attorney-general-bonta-secures-14-million-settlement-mobile-app-gaming-company)). | The way out must be in the app. | *Settings → Terms and privacy → Ad choices*. It appears once the US states message exists in AdMob ([LAUNCH_STEPS.md](LAUNCH_STEPS.md), step 5). |
| **Big Fish Casino**: virtual chips were "a thing of value", so the game was illegal gambling in Washington ([ruling, 2018](https://law.justia.com/cases/federal/appellate-courts/ca9/16-35010/16-35010-2018-03-28.html)). | Never let coins look like money. | Coins can't be bought, sold or exchanged, the wheel never costs money. Terms 5. |
| **Genshin Impact** paid $20 million in 2025: loot boxes with unclear odds, and data of children ([FTC](https://ftc.gov/business-guidance/blog/2025/01/level-tips-businesses-ftcs-settlement-genshin-impact-developer-hoyoverse)). | Paid chance and children are the most dangerous mix. | No paid chance. The button says what the wheel can give. 13+. |
| **Electronic Arts** was sued in 2020 for secretly changing the difficulty; the case was dropped after its engineers explained the game ([PC Gamer](https://www.pcgamer.com/fifa-dynamic-difficulty-lawsuit-dropped-after-plaintiffs-talk-to-eas-engineers)). | Say that the game adapts, and never use it against the player. | Terms 9 and the privacy policy say so. The dealer never deals an impossible hand, and the difficulty never looks at ads (tests check both). |
| **Ubisoft** was sued for switching off *The Crew* ([PC Gamer](https://www.pcgamer.com/games/frances-leading-consumer-association-backed-by-stop-killing-games-sues-ubisoft-over-the-crew-shutdown)). | Say that a game can end. | Terms 9. Blox! also works without any server. |
| **Lumosity** paid $2 million for claims about the brain without proof ([FTC, 2016](https://ftc.gov/news-events/press-releases/2016/01/lumosity-pay-2-million-settle-ftc-deceptive-advertising-charges)). | Never promise that the game helps against stress. | Terms 10; "relaxing" is fine in the store, "reduces stress" is not. |
| **Addiction lawsuits** against game companies since 2025 ([Crowell](https://www.crowell.com/en/insights/client-alerts/gaming-addiction-litigation-turner-v-epic-games-and-roblox-and-what-it-means-for-the-industry)). | Warnings and fair design help. | Terms 10 (breaks, when to stop), no countdowns, every offer can be declined. |
| **Valve** gave up its forced arbitration in 2024, because thousands of players used it at once ([404 Media](https://www.404media.co/steam-removes-forced-arbitration-clause-gamers-can-now-sue-valve)). | Harsh clauses can hit the one who wrote them. | No arbitration: first write to us, 60 days to solve it, then the courts. Terms 18. |
| **Google** paid $8.25 million in 2026 over ads and data in children's apps ([ClassAction](https://www.classaction.org/news/8.25m-google-play-store-settlement-ends-class-action-lawsuit-over-alleged-collection-of-childrens-data)). | Care for young players must be in the code. | See "Young players" below. |

The other clauses follow what famous games have, in our own words:
[King](https://www.king.com/termsandconditions/) (a licence, not a sale; no real
value of game items; a limit on what can be claimed) and
[Supercell](https://supercell.com/en/terms-of-service/) (items may change or go).

## Rules for the two texts

* **Calm, complete, true.** They name kinds of information and purposes, not
  every single event; the full list is in [DATA.md](DATA.md). Nothing may be left
  out, denied or put where nobody looks: that is what the others paid for.
* **A plain page**, like those of [King](https://www.king.com/termsAndConditions),
  [Supercell](https://supercell.com/en/terms-of-service/) and
  [Playrix](https://playrix.com/terms/index.html): white, the phone's own font in
  its normal size, numbered paragraphs, no pictures or colours of the game. None
  of the three uses small print. Only the window with *Accept* looks like the
  game, as theirs do.
* **They must match the game.** `test/documents_test.dart` checks that every
  service in the app is named and that a few key facts stay in. New data or a new
  service: change the documents, the pages in `site/`, the Data safety form and
  `termsVersion` together.
* **The switch for the statistics** exists only where the player has a say of
  their own (`GameStats.optional`):

  | Where | What happens |
  |---|---|
  | Android, most places | Accepting the terms covers the statistics. No switch. |
  | Europe (EEA, UK, Switzerland) | A separate question after the first game, and the switch. The law asks for both. |
  | iPhone | The switch, because Apple wants an easy way out ([5.1.1](https://developer.apple.com/app-store/review/guidelines/#5.1.1)). |

  Whoever was asked once keeps the switch, also when travelling. So the Data
  safety form must say **required**: "optional" is only allowed if everybody can
  choose ([Google](https://support.google.com/googleplay/android-developer/answer/10787469)).

## Young players

New laws make app stores tell every app how old a player is. The game asks only
where that is the law ([Google's list](https://developer.android.com/distribute/age-appropriate-experiences/regional-protections)):

| Place | Since |
|---|---|
| Texas (SB 2420) | 4 June 2026, an appeal is running |
| Utah, Louisiana | 2026 |
| California (AB 1043), Brazil | January 2027 |
| Alabama | expected in the middle of 2027 |

What the game does (`lib/services/phone.dart`, `Phone.kt`):

* It asks Google Play whether such a law applies to this player. Usually not, and
  then nothing else happens.
* **Under 13:** no statistics at all, ads for general audiences only, never
  personalised. **13 to 17:** no personalised ads. No answer where one is due:
  treated like 13 to 17.
* The answer stays on the phone. It must never be used for statistics, marketing
  or anything but protection: Google forbids it
  ([rules](https://developer.android.com/google/play/age-signals/overview)).
* For everybody: ads up to "PG", so none for gambling or alcohol
  (`AdMobService.careFor`).

It works only in a game installed by Google Play. An APK sent by Claude gets an
error there and carries on as usual, so this can only be tried in the closed test.
Apple has its own way (*Declared Age Range*): needed before the App Store release.

## If somebody asks for their data

The privacy policy promises an answer, in most places within a month. Nothing is
stored under a name, so ask for the phone model, the country and when they last
played. With that, Google Analytics → *Explore* → *User explorer* finds the
installation, shows what was recorded and can delete it. Progress in Google Play
Games they delete [themselves](https://support.google.com/googleplay/answer/9130646).
Keep the letter and the answer.

## For the lawyer

1. The laws and courts of **your country** (Terms 18), the limit of USD 50, the
   one-year limit and "no class actions": what of this holds where?
2. **Representatives**: a developer outside the EU and the UK probably needs one
   in each for data protection ([Article 27](https://gdpr-info.eu/art-27-gdpr/)).
   There are companies that do this for a fee. Launching without Europe at first
   avoids the question.
3. **India**: from May 2027 a question of its own about data, players under 18
   count as children; a named contact for complaints
   ([rules for online games, 2026](https://www.scconline.com/blog/post/2026/04/25/promotion-and-regulation-of-online-gaming-rules-2026-key-highlights/)).
4. **Brazil**: rules for minors since March 2026
   ([Mayer Brown](https://www.mayerbrown.com/en/insights/publications/2026/04/enforcement-of-brazils-eca-digital-introduces-new-obligations-for-companies)).
   Is a wheel that only costs an ad fine?
5. **South Korea and Quebec**: is one *Accept* enough for the statistics there?
6. The documents are in **English only**, the game speaks 11 languages.
7. The **name** "Blox!" ([PLAY_STORE.md](PLAY_STORE.md), "Intellectual property").
