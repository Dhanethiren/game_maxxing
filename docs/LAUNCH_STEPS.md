# From here to "live on Google Play": the simple list

Everything in the game is done and tested. These steps need your own
accounts, so only you can do them. Two of them mostly mean waiting: open the
Play Console account (step 9) and look for testers (step 13) first, and do the
rest in the meantime. After each code change, tell Claude "build the release"
(or follow step 8 yourself).

## A. Real ads (AdMob)

1. **Create an AdMob account** at <https://admob.google.com> (free). Add your
   payment details under Payments, or you can't be paid.
2. **Add the app**: Apps → Add app → Android → "not published yet" → name it
   "Blox!". You get an **App ID** like `ca-app-pub-1234…~5678…`.
3. **Create two ad units** in that app:
   - one **Rewarded** ad unit (revive, double coins, extra spin, free coins);
   - one **Interstitial** ad unit (the rare full-screen ad between games).

   Each gives an **ad unit ID** like `ca-app-pub-1234…/9876…`.
4. **Put the three IDs in the game** (or send them to Claude and say "put my
   AdMob IDs in"):
   - App ID → `android/app/src/main/AndroidManifest.xml`
     (`com.google.android.gms.ads.APPLICATION_ID`);
   - the two ad unit IDs → `lib/ads/ad_service.dart`
     (`_releaseRewardedAndroid`, `_releaseInterstitialAndroid`).
5. **Privacy messages**: AdMob → Privacy & messaging. Create and publish two:
   - **European regulations** (Europe, UK). The game already shows it.
   - **US state regulations**, with "All current and future supported US states".
     Then players there find *Ad choices* in the settings. A game studio paid
     $1.4 million in 2025 because this was missing ([LEGAL.md](LEGAL.md)).
6. **Never tap your own real ads.** Add your phone as a test device: AdMob →
   Settings → Test devices.

## B. Website (privacy policy, terms, app-ads.txt), free

7. Host the 4 files in `site/` on a free GitHub Pages site:
   1. On GitHub, create a new **public** repository named exactly
      `Dhanethiren.github.io` (your user name + `.github.io`).
   2. Upload `site/index.html`, `site/privacy.html`, `site/terms.html` and
      `site/app-ads.txt` to it.
   3. Before uploading, fill in `[YOUR NAME OR STUDIO]`, `[YOUR CONTACT
      EMAIL]`, `[YOUR COUNTRY]` and `[DATE]` in the three pages, and the same
      in `PRIVACY.md` and `TERMS.md` (or send them to Claude and say "fill in
      my name"). Players see these texts inside the game. **Let a lawyer read
      both once before the launch**: they were written with care, but not by one.
      The questions to ask are at the end of [LEGAL.md](LEGAL.md).
   4. In `app-ads.txt`, replace the comment lines with the one line AdMob
      gives you (AdMob → Apps → app-ads.txt).
   5. In the repository: Settings → Pages → Deploy from branch → `main`.

   After a few minutes your site is `https://dhanethiren.github.io`, and the
   privacy policy is at `https://dhanethiren.github.io/privacy.html`. This
   works even if you make the game's own repository private.

## C. Signing key and build

8. **Create the upload key** once and keep it safe and private. Claude can make
   it in the cloud and send you the file: say "make my upload key". Then nothing
   has to be installed on your computer. If you lose it, the owner of the account
   can ask Google for [a new one](https://support.google.com/googleplay/android-developer/answer/9842756),
   but until then you can't update the app. To make it yourself:
   ```bash
   keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Then create `android/key.properties` (never commit it, never share it):
   ```
   storePassword=...
   keyPassword=...
   keyAlias=upload
   storeFile=/full/path/to/upload-keystore.jks
   ```
   Check that the Firebase file is in place: `android/app/google-services.json`
   (Firebase console → Project settings → Your apps). It is not in the
   repository; without it the game sends no statistics.
   Build the file you upload to Play:
   ```bash
   flutter build appbundle --release --obfuscate --split-debug-info=build/debug-info
   ```
   Check everything is ready:
   ```bash
   python3 tool/preflight.py
   ```
   It must say **0 blocking items**. Keep `build/debug-info` for each
   release (it turns crash reports back into readable text).

## D. Google Play

9. **Play Console account**: <https://play.google.com/console>, one-time
   US$25 fee. You must be
   [18 or older](https://support.google.com/googleplay/android-developer/answer/6112435),
   and Google may ask for an identity document and a card in your legal name. A
   personal account also has to confirm a real Android phone with the Play
   Console app. The checks can take a few days.

   **Think about your address before you sign up.** Google shows your legal
   name, your country and your developer email in the store, and your full
   address [if you "monetize"](https://support.google.com/googleplay/android-developer/answer/13628312).
   Its pages don't say clearly whether ads alone count; expect that they do.
   Every account must also say whether it is a "trader" in the EU and the UK
   ([declaration](https://support.google.com/googleplay/android-developer/answer/17594752):
   new accounts at once, others until 1 February 2027). Regular income from ads
   is one sign of a trader, and a trader's address and phone number are shown to
   players there. If you don't offer the game in the EEA and the UK, you can
   declare as a non-trader. A wrong answer can get the game removed.
10. **Create the app**: Create app → name "Blox! Relaxing Block Puzzle" → Game →
    Free.
11. **Fill in "App content"** (answers are in `docs/PLAY_STORE.md`):
    privacy policy URL from step 7; Ads: **Yes**; target audience **13+**;
    content rating questionnaire; Data safety (AdMob and Firebase collect
    app interactions, crash logs, diagnostics, approximate location and
    device IDs; Google Play Games adds user IDs).
12. **Store listing**: paste the text from `store/listings/en.md`, add the
    icon `store/icon-512.png`, the feature graphic
    `store/feature-graphic.png` and the screenshots in `store/screenshots/`
    and `store/screenshots_tablet/`. Then *Manage translations* → add the
    other 10 languages from `store/listings/`. Category: **Puzzle**; pick 5
    accurate tags.
13. **Closed test (required for new personal accounts)**: Testing → Closed
    testing → upload `app-release.aab` → invite **at least 12 testers**
    (friends and family with Android phones, by email or a Google Group) →
    they must stay opted in for **14 days in a row**.
14. **Apply for production**: after the 14 days, Dashboard → *Apply for
    production* and answer the short questions about your test.
15. **Release**: Production → Create release → upload the same (or a newer)
    `.aab` → Review → **Start rollout**. Google's review usually takes a few
    days. Then anyone can find and download Blox!.

## E. Saving progress online (Google Play Games)

The game can save a player's progress in the player's own Google account, so
that it goes on on a new phone. Everything is built in, but Google only lets it
in after you have registered the game. Until then the game hides the button.
Needs steps 9 and 10. It's best done before the closed test (step 13), so that
your testers try it too.

16. **Switch on the interface**: <https://console.cloud.google.com> → choose the
    project that Firebase made for you → search "Google Play Game Services API"
    → **Enable**.
17. **Connect the game**: Play Console → your game → Grow users → Play Games
    Services → Setup and management → **Configuration** → "Yes, my game already
    uses Google APIs" → choose the same project → **Use**.
18. On that page:
    - Properties → **Edit properties**: name "Blox!", description, icon, and
      switch **Saved Games** to **On** (it can take a day to start working);
    - Credentials → **Configure** the consent screen. The link leads to Google
      Cloud: for all users, with the scopes `games` and `games_lite`, then
      publish it;
    - Credentials → **Add credential** → Android → Create OAuth client: package
      name `com.gamemaxxing.blocks` and the **SHA-1** of the *app signing key*
      (Play Console → Test and release → Setup → App signing). For the test
      APKs that Claude sends you, add a second credential with the SHA-1 of the
      test key: ask Claude for it.
19. **Testers** tab: add your own Google account. Without that it doesn't work
    before the settings are published, and it can take a few hours.
20. **Give the ID to the game**: the *Project ID* under the game's name on the
    Configuration page (a long number). Send it to Claude, or press *Get
    resources* there and save the file as
    `android/app/src/main/res/values/games-ids.xml`. Then build again.
21. **Try it with two phones** with the same Google account: play on the first,
    leave the game, open it on the second. Then press **Publish** under Play
    Games Services → Setup and management → **Publishing**, before or together
    with the release of the game.

## F. After launch

22. **Link Firebase to BigQuery** as soon as the first strangers play
    (`docs/DATA.md`, "The blocks"): only games from that day on are kept. Once
    you have a few thousand players, improve the game step by step with 90/10
    tests: `docs/EXPERIMENTS.md`. Learning the best wording of the ad offers
    across *all* players can then close more of the gap shown in
    `test/real_data_test.dart`; ask Claude.
23. Watch **Android vitals** weekly (crash rate under 1.09%, ANR under
    0.47%) and **reply to reviews**.
24. Link AdMob to the published app (AdMob → App settings → link to Play)
    so the app-ads.txt check passes.
25. Later, for more reach: achievements in Google Play Games (IDs are
    ready), and the App Store (see `docs/APP_STORE.md`: needs an Apple
    developer account, US$99/year, and a Mac or a Mac build service).
