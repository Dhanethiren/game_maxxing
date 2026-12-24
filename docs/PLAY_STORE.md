# Google Play launch guide and policy audit

The status below reflects the app at version 2.9.0, checked in December 2026. Run `python3 tool/preflight.py` before every upload. It checks the
blocking items automatically.

## 1. Status at a glance

### Done in the app

- Targets **Android 16 (API 36)**. This is Play's current requirement for new
  apps and updates.
- All native libraries are **16 KB page-size aligned**. This is required for
  apps targeting Android 15+, and the preflight check verifies it.
- Release builds are **App Bundles (.aab)**, are not debuggable, and are
  universal across 32- and 64-bit ARM and x86_64.
- **Only normal permissions.** These come from the ads SDK: internet, network
  state, advertising ID, wake lock and a foreground service without a
  special type. There are no sensitive or runtime permissions, so no
  permission declarations are needed.
- **Google-certified consent (UMP)** for the EEA, UK and Switzerland, plus an
  in-app *Ad choices* button when Google requires one.
- **Only ads that suit the game**: up to "PG", so nothing about gambling or
  alcohol (`AdMobService.careFor`). Play wants ads that fit the rating of the
  game: a ["Teen" ad in a game for "Everyone"](https://support.google.com/googleplay/android-developer/answer/9857753)
  is its first example of a violation. "PG" is what AdMob allows
  [in family games](https://support.google.com/admob/answer/10477886) too. The
  limit in the code counts, not the one on the AdMob website.
- **Age laws** (Texas, California, Brazil and others): the game asks Google Play
  for the age group where the law wants it, and protects young players
  ([LEGAL.md](LEGAL.md)).
- **Ads follow AdMob placement rules**:
  - Every rewarded offer is opt-in and says *before* the ad plays that an ad
    will play and what you get.
  - A random reward (the extra spin) says it is random: "10 to 200 coins".
  - Interstitials only appear between games. Never at launch or exit, never
    on every tap, and always preloaded.
- **Real app icon**: adaptive icon, Android 13 themed icon, all iOS sizes,
  and a lavender launch screen.
- **Store graphics**: a 512 px icon, a 1024×500 feature graphic and five
  1080×1920 screenshots in `store/`.
- **Large screens and Android 16**: tablet and landscape layouts. Android 16
  ignores portrait locks on large screens, and the game handles that.
- **Edge-to-edge** (enforced on Android 15+): all screens use safe areas.
- **Predictive back**: the back gesture opens the pause menu instead of
  quitting mid-game.
- **No fake urgency**: no countdown timers on offers, and "No thanks" is
  always visible.
- **Fair play**: the piece dealer never deals a deliberately unplayable set to
  sell revives.

### Only you can do these (blocking)

| # | Item | Why it blocks |
|---|---|---|
| 1 | **Create an upload key** and `android/key.properties` (README step 3). | Play rejects bundles signed with the debug key. Back it up: if you lose it, you can't update the app until Google has [replaced it](https://support.google.com/googleplay/android-developer/answer/9842756). |
| 2 | **AdMob**: create the app plus a *Rewarded* and an *Interstitial* ad unit. Put the IDs in `AndroidManifest.xml` and `lib/ads/ad_service.dart`. | The app ships with Google's **test** IDs, which earn nothing. |
| 3 | **Privacy policy and terms**: fill in `PRIVACY.md` and `TERMS.md` (name, email, country, date) and host both pages from `site/`. | Play requires a privacy policy for any app with ads or that uses the advertising ID. |
| 4 | **Developer website with `app-ads.txt`** at the domain root. | AdMob is making app-ads.txt verification mandatory. Unverified apps can get limited ad serving. A GitHub *user* site (`yourname.github.io`) works; a project page does not, because it isn't at the domain root. |
| 5 | **Closed test: 12 testers for 14 days in a row.** | Required for personal developer accounts created after 13 Nov 2023 before you can apply for production. |

## 2. Policy audit

| Policy | Status | Evidence / action |
|---|---|---|
| Target API level (new apps: API 36) | ✅ | `targetSdkVersion 36` in the built APK. |
| 16 KB memory page support | ✅ | `tool/preflight.py` reads every 64-bit `.so`. Alignments are 16 KB or 64 KB. |
| App signing | ❌ you | Needs your upload key (blocking #1). Enrol in Play App Signing when you create the app. |
| Developer identity verification | ✅/you | Play Console verifies your identity at account setup. Android-wide verification starts 30 Sep 2026 in 4 countries and expands in 2027. Play apps are registered automatically. |
| Trader declaration (EEA, UK) | ❌ you | New since November 2026, [for every account](https://support.google.com/googleplay/android-developer/answer/17594752). Regular income from ads is one sign of a trader, whose address and phone number are shown to players in the EEA and the UK. Not offering the game there allows "non-trader". Details: [LAUNCH_STEPS.md](LAUNCH_STEPS.md), step 9. |
| User Data policy / privacy policy | ❌ you | `PRIVACY.md` is drafted; fill it in and host it (blocking #3). It must be linked in Play Console. |
| Consent before collecting data | ✅ | The start screen links the terms and the privacy policy and needs a tap on "Accept"; "Decline" closes the app. Nothing is sent before a yes. Google's [User Data policy](https://support.google.com/googleplay/android-developer/answer/10144311) asks for an extra notice on the screen itself only for data use that players wouldn't reasonably expect. Ads and play statistics in a free game are common, and the store page shows them too ("Contains ads", Data safety). If the game ever collects more, such as location, add that notice. |
| Terms and conditions | ❌ you | `TERMS.md` is drafted; fill it in together with the privacy policy. Play doesn't ask for terms, the game does. |
| Data safety form | Form to fill | Suggested answers in section 4. |
| Advertising ID declaration | Form to fill | Answer **Yes**, for **Advertising or marketing**, **Analytics** and **Fraud prevention, security and compliance**. |
| Ads policy: disruptive ads | ✅ | Interstitials are capped (first 3 games ad-free, 1 every 3 games, 3 minutes apart, 4 in the first half hour, then at most one more per 10 minutes) and only shown after the score screen, the placement Google's own [Better Ads Experiences page](https://support.google.com/googleplay/android-developer/answer/12271244) gives as an example of a natural break. |
| AdMob rewarded disclosure | ✅ (fixed now) | Every rewarded button names the ad and the reward, e.g. "Watch ad: ×2 coins", "Watch ad & spin" with "Prize is random: 10 to 200 coins". A window that opens by itself takes no touches for its first half second, so nobody starts an ad by accident. |
| AdMob interstitial placement | ✅ | Never on app launch or exit, never on every tap, always preloaded. |
| GDPR/UK consent (Google-certified CMP) | ✅ code / you | UMP is built in. **Create the GDPR message in AdMob → Privacy & messaging**, or no form shows. |
| US state privacy laws | ✅ code / you | The way out of personalised ads must be in the app. **Create the US states message** in the same place, with [all current and future states](https://support.google.com/admob/answer/10860309): then *Ad choices* appears in the settings of players there. |
| Age signals | ✅ code | Asked only where the law requires it, used only to protect, never stored outside the phone. It answers only in a game installed by Play, so try it in the closed test. |
| Families policy | ✅ | Target audience is 13+. Nothing in the art (plain blocks, no characters) or the wording is aimed at children; keep it that way in ads and the listing. |
| Simulated gambling / loot boxes | ✅ | The daily spin costs nothing (free or rewarded ad) and pays only in-game coins. If you ever **sell** spins or random items, you must show the odds before purchase. |
| Misleading claims / health | ⚠️ | Say "relaxing" and "calming". **Don't** claim it "reduces stress or anxiety" or treats anything. Unproven health claims break the Misleading Claims policy. |
| Intellectual property | ⚠️ you | The game code, art and sounds are original. **Check the name** "Blox!": it is short and easy to remember, but **the word is crowded**. Block games already called something like it (web search, December 2026): [Blox - The Game of Blocks](https://apps.apple.com/app/id1470664581), [Blox Tiles](https://apps.apple.com/ca/app/blox-tiles/id6476071819), [Bloxie - Block Puzzle](https://apps.apple.com/app/id6473837006) and [Blox block puzzle](https://sourceforge.net/app/blox-block-puzzle-game/android/) on Android. Roblox has opposed a "BLOX" trademark in games: it stopped "HOT BLOX" in May 2024, when the other side didn't answer ([case 91289835](https://ocr.docketalarm.com/cases/TTAB/91289835/Roblox_Corporation_v._High_5_Games_LLC)). We found no case against a game simply called "Blox". Expect other results next to yours in search, and don't register the name as a trademark without a lawyer. The app ID `com.gamemaxxing.blocks` is neutral, so the name can still change before the first upload. A web search is not a trademark search. Search USPTO/EUIPO and Play before launch. Renaming later loses ratings and search position. |
| Metadata policy | ✅ | The listing text below has no rankings, prices, "#1" claims or keyword stuffing. |
| Account deletion | n/a | The game has no accounts of its own. Progress saved with Google Play Games is in the player's own Google account, and Google [lets players delete it](https://support.google.com/googleplay/answer/9130646) there. |
| Google Play Games | ❌ you / ✅ code | Saving progress is built in and hidden until you enter your Play Games ID ([LAUNCH_STEPS.md](LAUNCH_STEPS.md), part E). It follows Google's [branding](https://developer.android.com/games/pgs/branding) and [quality](https://developer.android.com/games/pgs/quality) rules: Google's own icon on the button, a picture, a text and the playing time on the save, no sign-in before the terms are accepted. |
| Permissions | ✅ | No sensitive or runtime permissions. |

## 3. Step-by-step launch path

1. **Play Console account** ($25 one-time). Choose a *personal* or
   *organisation* account. Organisations need a D-U-N-S number but skip the
   12-tester rule.
2. **AdMob account**:
   - Add the app as "not yet published" and create both ad units.
   - Set up the **GDPR** message and the **US states** message. The privacy
     policy promises both.
   - Put the IDs into the code (blocking #2).
3. **Website + app-ads.txt**: publish the line AdMob gives you at
   `https://<your-domain>/app-ads.txt`. Add the same site as the *Website* in
   your Play listing.
4. **Privacy policy**: fill in `PRIVACY.md` and publish it on the same site,
   for example `https://<your-domain>/privacy`.
5. **Upload key**: follow the README, then build (obfuscated):
   ```bash
   flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info
   ```
   Then run:
   ```bash
   python3 tool/preflight.py
   ```
   All checks should pass.
6. **Create the app** in Play Console: Game, Free, category **Puzzle**.
7. **App content** forms (section 4), the **store listing** (section 5) and
   graphics from `store/`.
8. **Internal testing**: upload the `.aab` and install it on your phone from
   the Play link. Check ads (test devices), sound and the consent form.
9. **Closed testing**: 12+ testers who really play for 14 days. Collect
   feedback and fix issues.
10. **Apply for production access**. Answer the questionnaire about your
    testing honestly. Google reviews it.
11. **Production**: a staged rollout (for example 20% → 100%). Watch Android
    vitals (crashes and ANRs) and reviews.

## 4. Suggested App content answers

> You are legally responsible for these answers. Verify them against Google's
> current AdMob disclosure page for the SDK version you ship:
> https://developers.google.com/admob/android/privacy/play-data-disclosure

- **Ads**: Yes, the app contains ads.
- **App access**: All functionality is available without special access.
- **Target audience**: 13–15, 16–17 and 18+. Do not select under-13 groups.
- **Content rating (IARC)**:
  - Category: Game.
  - No violence, sexual content, language, drugs or gambling. The daily
    wheel is not simulated gambling: there is no wager and no casino game.
  - Users can't interact with each other.
  - No digital purchases (yet).
  - Expected result: Everyone / PEGI 3.
- **Advertising ID**: Yes, for advertising or marketing, analytics, and fraud
  prevention.
- **Data safety**:
  - *Does your app collect or share user data?* **Yes**, through the Google
    Mobile Ads SDK and through Firebase (game statistics and crash reports,
    see [DATA.md](DATA.md)).
  - *Encrypted in transit?* **Yes**.
  - *Way to request deletion?* **Yes**, by email: the privacy policy says how, and
    statistics are deleted after 14 months by themselves. There are no user
    accounts.
  - Data types, for the Ads SDK and Firebase together:

    | Category | Data type |
    |---|---|
    | Location | **Approximate location** (from IP address) |
    | App activity | **App interactions** |
    | App info and performance | **Crash logs**, **Diagnostics** |
    | Device or other IDs | **Device or other IDs** |
    | Personal info | **User IDs**, once Google Play Games is switched on (the player's Play Games ID and name) |

    Purposes: **Advertising or marketing**, **Analytics**, and **Fraud
    prevention, security and compliance**.
  - Whether the phone is online and how smoothly the game runs count as
    **Diagnostics**. Blocks and moves are **App interactions**. The tests on a
    small group ([EXPERIMENTS.md](EXPERIMENTS.md)) add no new type: Firebase
    Remote Config uses the random number of the installation (**Device or other
    IDs**), for **Analytics**.
  - Is the data required, or can users choose? **Required**, for every type.
    "Optional" is only allowed if [all users can choose](https://support.google.com/googleplay/android-developer/answer/10787469),
    and only players in Europe and on iPhone have the switch.
  - The **age group** stays on the phone, so it isn't "collected".
  - With Google Play Games, the saved progress goes into the player's own Google
    account. Google lists what its part collects under
    [data collection](https://developer.android.com/games/pgs/data-collection):
    add those types too. The player's Play Games name and ID stay with Google and
    on the phone; the game sends them nowhere.
  - Settings and offer preferences never leave the phone. Data processed only on
    the device doesn't count as "collected".
- **Health apps**: No health features. **News**, **Government**,
  **Financial features**: No.

## 5. Store listing text

The current, discovery-optimised title, descriptions, tags and graphics list
are in **[PLAY_DISCOVERY.md, section 5](PLAY_DISCOVERY.md#5-store-listing-text-updated)**.

Graphics:
- icon: `store/icon-512.png`
- feature graphic: `store/feature-graphic.png`
- phone screenshots: `store/screenshots/`
- tablet screenshots (portrait and landscape): `store/screenshots_tablet/`

## 6. If you also want the Apple App Store (iPhone)

The Flutter code already builds for iOS, but Apple has its own requirements:
- **Apple Developer Program** ($99 a year).
- **A Mac with Xcode** to build and upload. This can't be done in this Linux
  cloud workspace; a macOS CI service can do it instead.
- **App Tracking Transparency**: add `NSUserTrackingUsageDescription` to
  `Info.plist` and show the ATT prompt (UMP can show Google's IDFA explainer
  first). *Not implemented yet.* Personalised ads on iOS need it.
- **SKAdNetwork IDs**: add Google's full recommended list to `Info.plist`.
  Only Google's own ID is there now.
- **Privacy manifest**: check Xcode's privacy report. Flutter and the plugins
  include their own manifests; add `PrivacyInfo.xcprivacy` if Xcode reports
  missing required-reason APIs.
- **App Privacy labels** in App Store Connect, the iOS equivalent of Data
  safety.
- **A separate AdMob app and ad units** for iOS.
- **Screenshots**: 6.9" iPhone (for example 1320×2868), plus 13" iPad if you
  support iPad.

## 7. Recommended improvements (with reasons)

Ordered by impact. **P0** = do before launch, **P1** = soon after,
**P2** = when you can.

| P | Improvement | Why |
|---|---|---|
| P0 | **Trademark check / possible rename** | "Calm" is a strong brand in relaxation apps. An IP complaint can pull the listing, and renaming after launch throws away reviews and search ranking. It's free to fix now. |
| Done | **Crash reporting (Firebase Crashlytics)** | In since 2.3.0, see [DATA.md](DATA.md). Play lowers the visibility of apps with high crash or ANR rates (Android vitals), so watch it weekly. |
| P0 | **Real-device testing on 2–3 cheap phones**, plus Play's pre-launch report | Everything so far was tested in a browser and the test renderer. Low-end GPUs, audio latency and ad SDK behaviour can only be checked on hardware. |
| Done | **Analytics + Remote Config** (Firebase) | Analytics is in since 2.3.0 ([DATA.md](DATA.md)), tests on a small group of players since 2.8.0 ([EXPERIMENTS.md](EXPERIMENTS.md)). |
| P1 | **"Remove ads" one-time purchase** (Play Billing) | Woodoku's reviews complain there's no way to remove ads, and players who hate ads will pay. Keep rewarded ads available as an optional choice. |
| P1 | **In-app review prompt** after a happy moment (new best, Journey level 10) | Ratings drive store ranking and conversion. Google's In-App Review API is the allowed way to ask. |
| P1 | **Localisation** (store listing first, then UI) | Block Blast's audience is global. A translated listing lifts installs in each market; start with es, pt-BR, id, hi, de, fr, ja. |
| P2 | **Colour-blind support** (a small symbol per block colour, or a high-contrast theme) | Colours in every theme are now clearly different (checked by a test), but some pairs still look alike to colour-blind players. Colour never affects the rules, so this is about comfort. About 1 in 12 men has colour-vision deficiency. |
| P2 | **Smaller download**: compress sound effects (OGG/Opus on Android) | Sounds are 6.5 MB of WAV. Each player downloads about 20 MB thanks to App Bundle splits, and smaller still converts better on slow or expensive data. |
| P2 | **Odds screen for the daily spin** (an "i" button showing each prize's chance) | Not required while spins are free, but it builds trust, and it becomes mandatory if spins are ever sold. |

## 8. Could Block Blast's maker take legal action?

*This is research, not legal advice. For certainty before you spend money on
marketing, ask an IP lawyer.*

**Anyone can file a complaint. The real question is whether it would hold
up.** Here is how the law has treated cases like this:

| Case | What happened | What it means for us |
|---|---|---|
| *Tetris Holding v. Xio* (US, 2012) | A clone lost. Game **rules and mechanics are not protected**, but the specific *look* (piece styling, board appearance, overall visual expression) is. Xio copied it wholesale. | Using the same *kind* of game (grid, pieces, line clears) is fine. Copying how another game *looks* is not. |
| *Spry Fox v. 6waves* (US, 2012, settled) | The court said nobody owns the idea of the game, but very similar art and style could be infringement. | The same lesson: ideas are free, expression is protected. |
| **Aretis (Hungry Studio, Block Blast) v. Oakever Games** (N.D. Cal., filed May 2025, Hungry Studio won in April 2026) | The complaint was about QBlock using "essentially the same **artwork and design interface**" and **sound effects** as Block Blast. It was **not** about the rules. Oakever lost and rebranded. | Block Blast's maker *does* sue copycats, so take this seriously. They went after **art, UI and audio**. |

**Where Blox! stands today**

| Area | Status |
|---|---|
| Mechanics: 8×8 grid, 3 pieces, row/column clears | Shared by the whole genre (1010!, Woodoku, Blockudoku, Block Blast) and not protectable. |
| Name | ⚠️ "Blox" is used by other block puzzles (see Intellectual property above). |
| Logo, icon | Original: our own letter shapes and blocks, modelled and rendered by `tool/art/`. |
| Art | Original and generated by our own code (`tool/art/`, `lib/ui/block_painter.dart`). Block Blast uses glossy, jewel-like blocks on a dark navy board; ours are plain and pastel, close up without a gap and sit on a white tray. The dark theme is warm plum, on purpose. |
| Interface | Our own layout and styling: rendered block landscapes, light cards, buttons drawn in code, a road map with our own lands. |
| Sounds and music | 100% synthesised from scratch by our own engine (`tool/sound/synth_core.js`). None of their audio. |
| Code | Written for this project. |
| Modes | The *idea* of a level mode is generic. Our Journey uses generated symmetric boards and gem goals, not Block Blast's jigsaw-picture levels. |

**Risk: low**, provided you keep it that way:
1. **Never use "Block Blast"** (or "Blast") in the app name, store listing,
   keywords, ads, screenshots or icon.
2. **Don't move the look towards theirs**: no dark-navy board with neon
   blocks, no copied screens, praise animations or sounds from their game.
3. **Keep the git history**: it shows independent creation, and the
   asset-generator scripts prove the art and sounds are original.
4. **Make the GitHub repository private** before launch. The internal research
   notes name competitor games; that's normal design research, but no need to
   publish it.
5. **Be ready for a takedown notice**: Play acts on DMCA complaints even when
   they're weak (Block Blast itself was briefly removed after one). You can
   file a counter-notice with the evidence above.

Sources:
- [Tetris v. Xio summary (Loeb & Loeb)](https://www.loeb.com/en/insights/publications/2012/06/tetris-holding-llc-v-xio-interactive-inc)
- [Spry Fox v. 6waves (MCV)](https://mcvuk.com/development-news/court-denies-motion-to-dismiss-spry-fox-vs-6waves)
- [Aretis v. Oakever (Justia docket)](https://dockets.justia.com/docket/california/candce/3:2025cv04570/450329)
- [Oakever cloning accusations (mobilegamer.biz)](https://mobilegamer.biz/vita-mahjong-amaze-go-and-meowdoku-maker-oakever-games-fights-cloning-accusations/)
- [Block Blast removed from Google Play (Gamigion)](https://www.gamigion.com/the-worlds-biggest-mobile-puzzle-game-block-blast-removed-from-google-play/)

## Sources

- Target API: https://developer.android.com/google/play/requirements/target-sdk
- 16 KB pages: https://developer.android.com/guide/practices/page-sizes
- Closed-testing rule: https://support.google.com/googleplay/android-developer/answer/14151465
- Developer verification: https://android-developers.googleblog.com/2026/06/android-developer-verification.html
- AdMob Data safety disclosure: https://developers.google.com/admob/android/privacy/play-data-disclosure
- AdMob rewarded ads policy: https://support.google.com/admob/answer/7313578
- AdMob interstitial guidance: https://support.google.com/admob/answer/6066980
- app-ads.txt: https://support.google.com/admob/answer/9363762
- Store graphics: https://support.google.com/googleplay/android-developer/answer/9866151
- Families / target audience: https://support.google.com/googleplay/android-developer/answer/9867159
- iOS IDFA/ATT with AdMob: https://developers.google.com/admob/flutter/privacy/idfa
