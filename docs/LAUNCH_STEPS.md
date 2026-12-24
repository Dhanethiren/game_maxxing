# From here to "live on Google Play": the simple list

Everything in the game is done and tested. These steps need your own
accounts, so only you can do them. Do them in order. After each code change,
tell Claude "build the release" (or follow step 8 yourself).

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
5. **Consent message** (required for players in Europe/UK): AdMob → Privacy
   & messaging → European regulations → create and publish a message. The
   game already shows it.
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
      my name"). Players see these texts inside the game. If you can, let a
      lawyer read the terms once: they were written with care, but not by one.
   4. In `app-ads.txt`, replace the comment lines with the one line AdMob
      gives you (AdMob → Apps → app-ads.txt).
   5. In the repository: Settings → Pages → Deploy from branch → `main`.

   After a few minutes your site is `https://dhanethiren.github.io`, and the
   privacy policy is at `https://dhanethiren.github.io/privacy.html`. This
   works even if you make the game's own repository private.

## C. Signing key and build

8. **Create the upload key** once, on your computer, and keep it safe
   (losing it means you can't update the app):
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
   US$25 fee and identity verification (can take a few days).
10. **Create the app**: Create app → name "Blox! Relaxing Block Puzzle" → Game →
    Free.
11. **Fill in "App content"** (answers are in `docs/PLAY_STORE.md`):
    privacy policy URL from step 7; Ads: **Yes**; target audience **13+**;
    content rating questionnaire; Data safety (AdMob and Firebase collect
    app interactions, crash logs, diagnostics, approximate location and
    device IDs).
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

## E. After launch

16. Optional, once you have players: the on-device model can only learn
    from one player's few answers. Learning the best wording across *all*
    players (for example Firebase Remote Config A/B testing) can close more
    of the gap shown in `test/real_data_test.dart`. The statistics needed
    for it are already collected (`docs/DATA.md`); ask Claude when you have
    a few thousand players.
17. Watch **Android vitals** weekly (crash rate under 1.09%, ANR under
    0.47%) and **reply to reviews**.
18. Link AdMob to the published app (AdMob → App settings → link to Play)
    so the app-ads.txt check passes.
19. Later, for more reach: Play Games Services + achievements (IDs are
    ready), and the App Store (see `docs/APP_STORE.md`: needs an Apple
    developer account, US$99/year, and a Mac or a Mac build service).
