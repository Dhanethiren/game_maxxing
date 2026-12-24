import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../l10n/l10n.dart';
import '../audio/sound_service.dart';
import '../services/reward_offers.dart';
import '../services/achievements.dart';
import '../services/progression.dart';
import 'document_screen.dart';
import 'game_theme.dart';
import 'widgets.dart';

// ------------------------------------------------------------------- revive

/// "Watch an ad to continue?" Wording comes from the ML-chosen [variant].
/// No countdown timer and a clear "No thanks": the game is meant to lower
/// stress, and Google Play bans misleading ad prompts.
///
/// [goal] is how much of a Journey level's goal is done (0..1), null in
/// Classic, where [score] is measured against [bestScore].
Future<bool> showReviveOffer(
  BuildContext context, {
  required OfferVariant variant,
  required int score,
  required int bestScore,
  double? goal,
}) async {
  final l = context.l10n;
  final (title, body) = switch (variant) {
    // "So close!" must be true: only near the goal, never "100%".
    OfferVariant.progress when goal != null =>
      goal >= RewardOffers.highStakes
          ? (l.reviveCloseTitle, l.reviveLevelBody((goal * 100).floor()))
          : (l.reviveQuickTitle, l.reviveQuickBody),
    OfferVariant.progress when score >= bestScore && score > 0 => (
      l.reviveGreatTitle,
      l.reviveGreatBody(score),
    ),
    OfferVariant.progress
        when score >= bestScore * RewardOffers.highStakes && score > 0 =>
      (l.reviveCloseTitle, l.reviveCloseBody(bestScore - score, bestScore)),
    OfferVariant.calm => (l.reviveCalmTitle, l.reviveCalmBody),
    _ => (l.reviveQuickTitle, l.reviveQuickBody),
  };
  final result = await showSoftDialog<bool>(
    context,
    name: 'revive_offer',
    dismissible: false,
    (context) => DialogFrame(
      title: title,
      picture: GameIcon.heart,
      children: [
        bodyText(context, body),
        SizedBox(height: 22 * uiScale(context)),
        SoftButton(
          label: l.watchAdContinue,
          kind: ButtonKind.reward,
          large: true,
          onPressed: () => Navigator.pop(context, true),
        ),
        SizedBox(height: 6 * uiScale(context)),
        QuietButton(
          label: l.noThanks,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// After a losing streak: a second chance as a present, without an ad.
Future<bool> showFreeRevive(BuildContext context) async {
  final l = context.l10n;
  final result = await showSoftDialog<bool>(
    context,
    name: 'free_revive',
    dismissible: false,
    (context) => DialogFrame(
      title: l.reviveFreeTitle,
      picture: GameIcon.heart,
      children: [
        bodyText(context, l.reviveFreeBody),
        SizedBox(height: 22 * uiScale(context)),
        SoftButton(
          label: l.reviveFreeButton,
          large: true,
          onPressed: () => Navigator.pop(context, true),
        ),
        SizedBox(height: 6 * uiScale(context)),
        QuietButton(
          label: l.noThanks,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  return result ?? false;
}

// -------------------------------------------------------------------- pause

enum PauseChoice { resume, restart, home }

Future<PauseChoice> showPauseMenu(BuildContext context) async {
  final choice = await showSoftDialog<PauseChoice>(context, name: 'pause', (
    context,
  ) {
    final s = uiScale(context);
    return DialogFrame(
      title: context.l10n.paused,
      children: [
        SoftButton(
          label: context.l10n.resume,
          icon: Icons.play_arrow_rounded,
          large: true,
          onPressed: () => Navigator.pop(context, PauseChoice.resume),
        ),
        SizedBox(height: 12 * s),
        // Side by side: two quieter choices under the main one.
        Row(
          children: [
            Expanded(
              child: SoftButton(
                label: context.l10n.restart,
                icon: Icons.refresh_rounded,
                kind: ButtonKind.secondary,
                onPressed: () => Navigator.pop(context, PauseChoice.restart),
              ),
            ),
            SizedBox(width: 10 * s),
            Expanded(
              child: SoftButton(
                label: context.l10n.home,
                icon: Icons.home_rounded,
                kind: ButtonKind.secondary,
                onPressed: () => Navigator.pop(context, PauseChoice.home),
              ),
            ),
          ],
        ),
        SizedBox(height: 22 * s),
        const _SettingsToggles(),
      ],
    );
  });
  return choice ?? PauseChoice.resume;
}

/// Asks before a game in progress is thrown away. True = go ahead.
Future<bool> confirmDiscard(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final yes = await showSoftDialog<bool>(
    context,
    name: 'confirm_restart',
    (context) => DialogFrame(
      title: title,
      children: [
        bodyText(context, body),
        SizedBox(height: 20 * uiScale(context)),
        SoftButton(
          label: action,
          icon: Icons.refresh_rounded,
          onPressed: () => Navigator.pop(context, true),
        ),
        SizedBox(height: 10 * uiScale(context)),
        SoftButton(
          label: context.l10n.cancel,
          kind: ButtonKind.secondary,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    ),
  );
  return yes ?? false;
}

// ----------------------------------------------------------------- settings

class _SettingsToggles extends StatelessWidget {
  const _SettingsToggles();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final p = app.profile;
    return Row(
      children: [
        _Toggle(
          on: Icons.volume_up_rounded,
          off: Icons.volume_off_rounded,
          label: context.l10n.sound,
          value: p.soundOn,
          set: (v) {
            p.setSoundOn(v);
            app.stats.setting('sound', on: v);
          },
        ),
        _Toggle(
          on: Icons.music_note_rounded,
          off: Icons.music_off_rounded,
          label: context.l10n.music,
          value: p.musicOn,
          set: (v) {
            p.setMusicOn(v);
            app.stats.setting('music', on: v);
          },
        ),
        _Toggle(
          on: Icons.vibration_rounded,
          off: Icons.mobile_off_rounded,
          label: context.l10n.vibrate,
          value: p.hapticsOn,
          set: (v) {
            p.setHapticsOn(v);
            app.stats.setting('vibration', on: v);
          },
        ),
      ],
    );
  }
}

/// A button that stays coloured while its setting is on.
class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.on,
    required this.off,
    required this.label,
    required this.value,
    required this.set,
  });

  final IconData on;
  final IconData off;
  final String label;
  final bool value;
  final ValueChanged<bool> set;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    // Equal thirds; a long translated label shrinks instead of overflowing.
    return Expanded(
      child: Semantics(
        toggled: value,
        child: Column(
          children: [
            PressCap(
              label: label,
              onPressed: () => set(!value),
              face: value ? theme.action : theme.tint,
              edge: value
                  ? tone(theme.action, -0.12, 1.05)
                  : tone(theme.tint, theme.dark ? -0.08 : -0.07, 1.1),
              radius: 18 * s,
              lip: 4 * s,
              child: SizedBox(
                width: 64 * s,
                height: 52 * s,
                child: Icon(
                  value ? on : off,
                  size: 27 * s,
                  color: value ? Colors.white : theme.textSoft,
                ),
              ),
            ),
            SizedBox(height: 7 * s),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4 * s),
              child: ExcludeSemantics(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 13.5 * s,
                      fontWeight: FontWeight.w500,
                      color: value ? theme.text : theme.textSoft,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showSettings(BuildContext context) async {
  final app = AppScope.read(context);
  final privacy = await app.offers.ads.privacyOptionsRequired().catchError(
    (_) => false,
  );
  if (!context.mounted) return;
  await showSoftDialog<void>(context, name: 'settings', (context) {
    final s = uiScale(context);
    return DialogFrame(
      title: context.l10n.settings,
      children: [
        const _SettingsToggles(),
        SizedBox(height: 14 * s),
        if (app.cloud.available) const _CloudRow(),
        QuietButton(
          label: context.l10n.termsPrivacy,
          icon: Icons.privacy_tip_outlined,
          onPressed: () => showPrivacy(context, adOptions: privacy),
        ),
        if (app.review.canOpenStore)
          QuietButton(
            label: context.l10n.rateGame,
            icon: Icons.star_rounded,
            onPressed: () {
              app.stats.storeOpened();
              app.review.openStoreListing();
            },
          ),
        SizedBox(height: 10 * s),
        SoftButton(
          label: context.l10n.done,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  });
}

// --------------------------------------------------- progress saved online

/// In the settings: the way to connect, or the good news that it is done.
class _CloudRow extends StatelessWidget {
  const _CloudRow();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.read(context);
    final l = context.l10n;
    return ListenableBuilder(
      listenable: app.cloud,
      builder: (context, _) => app.cloud.saved
          ? QuietButton(
              label: l.progressSaved,
              picture: GameIcon.playGames,
              color: readableOn(app.theme.action, app.theme.card),
              onPressed: null, // only good news
            )
          : QuietButton(
              label: l.saveProgress,
              picture: GameIcon.playGames,
              onPressed: () => showSaveProgress(context),
            ),
    );
  }
}

/// Offers to save the progress in the player's Google account.
Future<void> showSaveProgress(BuildContext context) =>
    showSoftDialog<void>(context, name: 'save_progress', (_) => const _Save());

class _Save extends StatefulWidget {
  const _Save();

  @override
  State<_Save> createState() => _SaveState();
}

class _SaveState extends State<_Save> {
  /// Null while the player hasn't tried yet.
  bool? _worked;
  bool _busy = false;

  Future<void> _connect() async {
    setState(() => _busy = true);
    final worked = await AppScope.read(context).cloud.connect();
    if (!mounted) return;
    setState(() {
      _worked = worked;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final s = uiScale(context);
    final done = _worked ?? false;
    return DialogFrame(
      title: done ? l.progressSaved : l.saveProgress,
      children: [
        bodyText(context, switch (_worked) {
          null => l.saveProgressInfo,
          true => l.progressSavedInfo,
          false => l.connectFailed,
        }),
        SizedBox(height: 20 * s),
        if (done)
          SoftButton(label: l.done, onPressed: () => Navigator.pop(context))
        else ...[
          SoftButton(
            label: l.connect,
            picture: GameIcon.playGames,
            onPressed: _busy ? null : _connect,
          ),
          SizedBox(height: 4 * s),
          QuietButton(
            label: l.notNow,
            onPressed: () {
              if (_worked == null) AppScope.read(context).cloud.declined();
              Navigator.pop(context);
            },
          ),
        ],
      ],
    );
  }
}

/// Progress from another phone has arrived.
Future<void> showWelcomeBack(BuildContext context) => showSoftDialog<void>(
  context,
  name: 'welcome_back',
  (context) => DialogFrame(
    title: context.l10n.welcomeBack,
    picture: GameIcon.trophy,
    children: [
      bodyText(context, context.l10n.progressLoaded),
      SizedBox(height: 20 * uiScale(context)),
      SoftButton(
        label: context.l10n.ok,
        onPressed: () => Navigator.pop(context),
      ),
    ],
  ),
);

// -------------------------------------------------------- terms and privacy

/// The documents, Google's ad choices where they apply, and the way to switch
/// the statistics off.
Future<void> showPrivacy(
  BuildContext context, {
  required bool adOptions,
}) => showSoftDialog<void>(context, name: 'privacy', (context) {
  final app = AppScope.of(context);
  final s = uiScale(context);
  final l = context.l10n;
  final stats = app.stats.available;
  // Where the player had to say yes, taking it back must be just as easy
  // (EU law), and Apple wants it easy to find for everyone. Elsewhere it
  // is one step further.
  final easy = app.stats.mustAsk || defaultTargetPlatform == TargetPlatform.iOS;
  return DialogFrame(
    title: l.termsPrivacy,
    children: [
      if (stats && easy) const _StatsSwitch(),
      QuietButton(label: l.termsOfUse, onPressed: () => showTerms(context)),
      QuietButton(label: l.privacyPolicy, onPressed: () => showPolicy(context)),
      if (adOptions)
        QuietButton(
          label: l.adChoices,
          onPressed: app.offers.ads.showPrivacyOptions,
        ),
      if (stats && !easy)
        QuietButton(
          label: l.gameStats,
          onPressed: () => showSoftDialog<void>(
            context,
            name: 'statistics',
            (context) => DialogFrame(
              title: l.gameStats,
              children: [
                bodyText(context, l.statsInfo),
                SizedBox(height: 10 * s),
                const _StatsSwitch(),
                SizedBox(height: 14 * s),
                SoftButton(
                  label: l.done,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      SizedBox(height: 10 * s),
      SoftButton(label: l.done, onPressed: () => Navigator.pop(context)),
    ],
  );
});

/// Turns the statistics off, or on again.
class _StatsSwitch extends StatelessWidget {
  const _StatsSwitch();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = uiScale(context);
    return MergeSemantics(
      child: Row(
        children: [
          Expanded(
            child: Text(
              context.l10n.statsSwitch,
              style: TextStyle(
                fontSize: 16 * s,
                fontWeight: FontWeight.w500,
                color: app.theme.text,
              ),
            ),
          ),
          SizedBox(width: 10 * s),
          Switch(
            value: app.stats.wanted,
            activeTrackColor: app.theme.action,
            onChanged: (yes) {
              app.tap();
              app.stats.choose(yes);
            },
          ),
        ],
      ),
    );
  }
}

/// "Help make Blox! better?", asked once where the law wants a yes first. Both
/// answers are equally easy, and closing it is a no: nobody is asked twice.
Future<void> showStatsQuestion(BuildContext context) async {
  final app = AppScope.read(context);
  final yes = await showSoftDialog<bool>(context, name: 'stats_question', (
    context,
  ) {
    final l = context.l10n;
    final s = uiScale(context);
    return DialogFrame(
      title: l.statsTitle,
      children: [
        bodyText(context, '${l.statsInfo} ${l.statsChange}'),
        SizedBox(height: 20 * s),
        SoftButton(
          label: l.statsYes,
          onPressed: () => Navigator.pop(context, true),
        ),
        SizedBox(height: 10 * s),
        SoftButton(
          label: l.noThanks,
          kind: ButtonKind.secondary,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
  });
  await app.stats.choose(yes ?? false);
}

// ------------------------------------------------------------- daily reward

/// Shows the 7-day login streak and lets the player claim today's coins,
/// optionally doubled with a rewarded ad. Returns the coins claimed.
Future<int> showDailyReward(BuildContext context) async {
  final app = AppScope.read(context);
  final day = app.profile.claimableDailyDay();
  if (day == null) {
    // Already claimed today: show the streak instead.
    await showSoftDialog<void>(
      context,
      name: 'daily',
      (context) => DialogFrame(
        title: context.l10n.dayStreak(app.profile.dailyStreak),
        picture: GameIcon.gift,
        children: [
          bodyText(
            context,
            context.l10n.rewardCollected(app.profile.dailyStreak % 7 + 1),
          ),
          SizedBox(height: 20 * uiScale(context)),
          SoftButton(
            label: context.l10n.ok,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
    );
    return 0;
  }
  final base = Progression.dailyRewards[day - 1];
  final decision = app.offers.decide(OfferPlacement.dailyBonus);
  final l = context.l10n;
  final adLabel = switch (decision.variant) {
    OfferVariant.quick => l.dailyDoubleQuick,
    OfferVariant.progress => l.dailyDoubleProgress(base * 2),
    OfferVariant.calm => l.dailyDoubleCalm,
  };
  var offered = false; // the ad button could really be tapped
  var answered = false;
  var busy = false;

  final claimed = await showSoftDialog<int>(
    context,
    name: 'daily',
    dismissible: false,
    (context) {
      final s = uiScale(context);
      return DialogFrame(
        title: l.dailyReward,
        picture: GameIcon.gift,
        children: [
          bodyText(context, l.dailyRewardHint),
          SizedBox(height: 16 * s),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6 * s,
            runSpacing: 6 * s,
            children: [
              for (var d = 1; d <= 7; d++) _DayTile(day: d, today: day),
            ],
          ),
          SizedBox(height: 20 * s),
          // This pop-up often opens right after the app does, before the first
          // ad has arrived: the button lights up as soon as there is one.
          ListenableBuilder(
            listenable: app.offers.ads.changes,
            builder: (context, _) {
              final ready = app.offers.ads.isReady;
              offered |= ready;
              return SizedBox(
                width: double.infinity,
                child: SoftButton(
                  label: adLabel,
                  kind: ButtonKind.reward,
                  large: true,
                  onPressed: !ready && !busy
                      ? null
                      : () async {
                          // One tap only: a quick double tap must not claim the
                          // plain reward while the ad for the doubled one plays.
                          if (busy) return;
                          busy = true;
                          answered = true;
                          await app.offers.recordAnswer(
                            decision,
                            accepted: true,
                          );
                          final earned = await app.offers.watchAd(
                            decision.placement.name,
                          );
                          final coins = await app.profile.claimDaily(
                            multiplier: earned ? 2 : 1,
                          );
                          if (context.mounted) Navigator.pop(context, coins);
                        },
                ),
              );
            },
          ),
          SizedBox(height: 11 * s),
          SoftButton(
            label: l.claimCoins(base),
            kind: ButtonKind.secondary,
            onPressed: () async {
              if (busy) return;
              busy = true;
              final coins = await app.profile.claimDaily();
              if (context.mounted) Navigator.pop(context, coins);
            },
          ),
        ],
      );
    },
  );
  // Only an offer that could be taken teaches the wording anything.
  if (offered && !answered) {
    await app.offers.recordAnswer(decision, accepted: false);
  }
  if ((claimed ?? 0) > 0) {
    app.stats.dailyReward(day);
    app.sound.play(Sfx.levelup);
    await app.checkStatAchievements(); // 7-day streak
  }
  return claimed ?? 0;
}

/// One day of the login calendar. Day 7 is wide: the big one.
class _DayTile extends StatelessWidget {
  const _DayTile({required this.day, required this.today});
  final int day;
  final int today;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final now = day == today, past = day < today, big = day == 7;
    final ink = now ? Colors.white : (past ? theme.textSoft : theme.text);
    return Container(
      width: (big ? 126 : 60) * s,
      height: 80 * s,
      decoration: BoxDecoration(
        color: now ? theme.action : theme.tint,
        borderRadius: BorderRadius.circular(18 * s),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            context.l10n.dayShort(day),
            style: TextStyle(
              fontSize: 12 * s,
              height: 1.1,
              fontWeight: FontWeight.w500,
              color: ink,
            ),
          ),
          SizedBox(height: 2 * s),
          past
              ? Icon(
                  Icons.check_circle_rounded,
                  size: 30 * s,
                  color: Signal.good,
                )
              : GameIconView(
                  big ? GameIcon.gift : GameIcon.coin,
                  size: (big ? 36 : 30) * s,
                ),
          Text(
            '${Progression.dailyRewards[day - 1]}',
            style: TextStyle(
              fontSize: 14 * s,
              height: 1.2,
              fontWeight: FontWeight.w700,
              color: ink,
            ),
          ),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------------- goals

/// Today's three goals with progress bars.
Future<void> showGoals(BuildContext context) {
  final app = AppScope.read(context);
  final missions = app.profile.missions().missions;
  return showSoftDialog<void>(context, name: 'goals', (context) {
    final s = uiScale(context);
    return DialogFrame(
      title: context.l10n.todaysGoals,
      picture: GameIcon.target,
      children: [
        bodyText(context, context.l10n.goalsHint),
        SizedBox(height: 16 * s),
        for (final m in missions) _MissionRow(m),
        SizedBox(height: 8 * s),
        SoftButton(
          label: context.l10n.ok,
          onPressed: () => Navigator.pop(context),
        ),
        SizedBox(height: 4 * s),
        QuietButton(
          label: context.l10n.achievementsCount(
            app.profile.unlockedAchievements.length,
            Achievement.values.length,
          ),
          icon: Icons.emoji_events_rounded,
          onPressed: () {
            Navigator.pop(context);
            showAchievements(context);
          },
        ),
      ],
    );
  });
}

class _MissionRow extends StatelessWidget {
  const _MissionRow(this.mission);
  final Mission mission;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Padding(
      padding: EdgeInsets.only(bottom: 10 * s),
      child: TintBox(
        padding: EdgeInsets.fromLTRB(14 * s, 10 * s, 12 * s, 12 * s),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mission.titleIn(context.l10n),
                    style: TextStyle(
                      fontSize: 14.5 * s,
                      fontWeight: FontWeight.w500,
                      color: theme.text,
                    ),
                  ),
                  SizedBox(height: 6 * s),
                  SoftProgress(value: mission.fraction, height: 10 * s),
                ],
              ),
            ),
            SizedBox(width: 12 * s),
            if (mission.done)
              Icon(Icons.check_circle_rounded, color: Signal.good, size: 32 * s)
            else ...[
              GameIconView(GameIcon.coin, size: 24 * s),
              SizedBox(width: 4 * s),
              Text(
                '${mission.reward}',
                style: TextStyle(
                  fontSize: 15 * s,
                  fontWeight: FontWeight.w700,
                  color: theme.text,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------- achievements

Future<void> showAchievements(BuildContext context) {
  final app = AppScope.read(context);
  final have = app.profile.unlockedAchievements;
  return showSoftDialog<void>(context, name: 'achievements', (context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return DialogFrame(
      title: context.l10n.achievements,
      picture: GameIcon.trophy,
      footer: SoftButton(
        label: context.l10n.ok,
        onPressed: () => Navigator.pop(context),
      ),
      children: [
        bodyText(
          context,
          context.l10n.achievementsSummary(
            have.length,
            Achievement.values.length,
            Achievement.reward,
          ),
        ),
        SizedBox(height: 14 * s),
        for (final a in Achievement.values)
          Padding(
            padding: EdgeInsets.only(bottom: 10 * s),
            child: Row(
              children: [
                GameIconView(
                  have.contains(a.id) ? GameIcon.trophy : GameIcon.lock,
                  size: 34 * s,
                ),
                SizedBox(width: 11 * s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.titleIn(context.l10n),
                        style: TextStyle(
                          fontSize: 14.5 * s,
                          fontWeight: FontWeight.w700,
                          color: theme.text,
                        ),
                      ),
                      Text(
                        a.descriptionIn(context.l10n),
                        style: TextStyle(
                          fontSize: 12.5 * s,
                          color: theme.textSoft,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  });
}
