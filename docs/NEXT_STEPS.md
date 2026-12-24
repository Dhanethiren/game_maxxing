# Paused work (resume when the owner says so)

Status on 2026-12-24: nothing paused. v2.9.0 (sound only in the headphones, no statistics switch outside Europe, full terms and privacy policy: `docs/LEGAL.md`) is done; what is left needs the owner's accounts, see `docs/LAUNCH_STEPS.md`. History: on 2026-12-11, Bug review fixes are done and pushed (commit d2d5a2a).
Still to do, in this order:

1. **DONE (2026-12-20):** on real effect sizes from 22,086 Upworthy tests the
   compact model ties the old larger one (31.6/32.9/34.2% vs 31.5/32.8/34.2%
   accepted over 10/30/100 offers; random 30.1-30.3%, best possible 37.6%),
   so it was not enlarged. Regression test: `test/real_data_test.dart`.
   Tested again for v2.2.0 after it was tuned to follow a changed taste
   faster: 31.7/32.8/34.0% on the same data, and in simulated players up to
   8 points more accepted offers than random wording, 0 where the wording
   makes no difference (`test/pacing_model_test.dart`).
   **Validate the ad-offer model on real human data.**
   - Needs network access to `osf.io`, `api.osf.io`, `files.osf.io`
     (approval card in the session) to download the Upworthy Research
     Archive (Matias et al., *Scientific Data* 2021): real clicks on 32,487
     tests of alternative wordings.
   - Compare the compact model (`lib/services/pacing.dart`) against the old
     larger LinUCB model (git history: `lib/ml/offer_optimizer.dart`) and
     random wording, using real effect sizes. Enlarge the model if the
     compact one is notably worse (owner allowed this).
   - Consider a "recovering" penalty for recently repeated wordings
     (Yancey & Settles, KDD 2020: repeated messages lose effect).
   - If access is denied: rely on published findings only and say so.
2. **DONE (v1.7.0):** streak repair, replay-neutral Journey streak and the
   gentle dealer after poor games. Remaining ideas below.
   **Retention changes backed by peer-reviewed research.**
   - Soften login-streak breaks: one missed day should not reset to day 1
     (Silverman & Barasch, *J. Consumer Research*, on broken streaks).
   - Only first-time Journey wins should raise the win-streak bonus.
   - Review against self-determination theory, flow and engagement-based
     difficulty adjustment (EA, WWW 2017), and the rewarded-ad findings
     (ISR "Flow of the Game": ads help most at challenging moments; offer
     frequency has an inverse-U effect on engagement).
3. **DONE (v1.7.0)**, and the launch checklist is in `docs/LAUNCH_STEPS.md`.
   **Final build and report.** Run all tests, build the release APK/AAB
   (`--obfuscate --split-debug-info=build/debug-info`), push, send the APK,
   and summarise with sources.
