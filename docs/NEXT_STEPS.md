# Paused work (resume when the owner says so)

Status on 2026-12-11. Bug review fixes are done and pushed (commit d2d5a2a).
Still to do, in this order:

1. **Validate the ad-offer model on real human data.**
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
