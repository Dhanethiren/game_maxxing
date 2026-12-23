import 'package:material_ui/material_ui.dart';

import '../app/app_scope.dart';
import '../l10n/l10n.dart';
import '../audio/sound_service.dart';
import '../services/reward_offers.dart';
import '../services/achievements.dart';
import '../services/progression.dart';
import 'block_face.dart';
import 'game_icons.dart';
import 'widgets.dart';

Future<T?> _softDialog<T>(
  BuildContext context,
  WidgetBuilder builder, {
  bool dismissible = true,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: dismissible,
    barrierLabel: context.l10n.close,
    barrierColor: const Color(0xFF1C0F33).withValues(alpha: 0.62),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (context, _, _) => builder(context),
    transitionBuilder: (context, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween(
          begin: 0.9,
          end: 1.0,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutBack)),
        child: child,
      ),
    ),
  );
}

class _DialogCard extends StatelessWidget {
  const _DialogCard({required this.title, this.peek, required this.children});
  final String title;
  final Peek? peek;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final s = uiScale(context);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 380 * s),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Material(
            color: Colors.transparent,
            child: PopCard(
              title: title,
              peek: peek,
              scrollable: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Buttons share one comfortable width.
                  for (final child in children)
                    child is SoftButton
                        ? ConstrainedBox(
                            constraints: BoxConstraints(minWidth: 236 * s),
                            child: child,
                          )
                        : child,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Peek _block(BuildContext context, int color, FaceMood mood) => Peek(
  color: AppScope.of(context).theme.blocks[color],
  look: color,
  mood: mood,
);

Widget _body(BuildContext context, String text) => Text(
  text,
  textAlign: TextAlign.center,
  style: TextStyle(
    fontSize: 16 * uiScale(context),
    color: AppScope.of(context).theme.textSoft,
    height: 1.35,
  ),
);

// ------------------------------------------------------------------- revive

/// "Watch an ad to continue?" Wording comes from the ML-chosen [variant].
/// No countdown timer and a clear "No thanks": the game is meant to lower
/// stress, and Google Play bans misleading ad prompts.
Future<bool> showReviveOffer(
  BuildContext context, {
  required OfferVariant variant,
  required int score,
  required int bestScore,
}) async {
  final l = context.l10n;
  final (title, body) = switch (variant) {
    OfferVariant.quick => (l.reviveQuickTitle, l.reviveQuickBody),
    OfferVariant.progress =>
      score >= bestScore && score > 0
          ? (l.reviveGreatTitle, l.reviveGreatBody(score))
          // "So close!" must be true: only near the best, never "100%".
          : score >= bestScore * 0.6 && score > 0
          ? (
              l.reviveCloseTitle,
              l.reviveCloseBody(score * 100 ~/ bestScore, bestScore),
            )
          : (l.reviveQuickTitle, l.reviveQuickBody),
    OfferVariant.calm => (l.reviveCalmTitle, l.reviveCalmBody),
  };
  final result = await _softDialog<bool>(
    context,
    dismissible: false,
    (context) => _DialogCard(
      title: title,
      peek: _block(context, 3, FaceMood.awake),
      children: [
        _body(context, body),
        const SizedBox(height: 22),
        SoftButton(
          label: l.watchAdContinue,
          icon: Icons.play_circle_rounded,
          color: ActionColor.play,
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(
            l.noThanks,
            style: TextStyle(color: AppScope.of(context).theme.textSoft),
          ),
        ),
      ],
    ),
  );
  return result ?? false;
}

// -------------------------------------------------------------------- pause

enum PauseChoice { resume, restart, home }

Future<PauseChoice> showPauseMenu(BuildContext context) async {
  final choice = await _softDialog<PauseChoice>(
    context,
    (context) => _DialogCard(
      title: context.l10n.paused,
      peek: _block(context, 0, FaceMood.asleep),
      children: [
        SoftButton(
          label: context.l10n.resume,
          icon: Icons.play_arrow_rounded,
          color: ActionColor.play,
          onPressed: () => Navigator.pop(context, PauseChoice.resume),
        ),
        const SizedBox(height: 10),
        SoftButton(
          label: context.l10n.restart,
          icon: Icons.refresh_rounded,
          outlined: true,
          onPressed: () => Navigator.pop(context, PauseChoice.restart),
        ),
        const SizedBox(height: 10),
        SoftButton(
          label: context.l10n.home,
          icon: Icons.home_rounded,
          outlined: true,
          onPressed: () => Navigator.pop(context, PauseChoice.home),
        ),
        const SizedBox(height: 14),
        const _SettingsToggles(),
      ],
    ),
  );
  return choice ?? PauseChoice.resume;
}

/// Asks before a game in progress is thrown away. True = go ahead.
Future<bool> confirmDiscard(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final yes = await _softDialog<bool>(
    context,
    (context) => _DialogCard(
      title: title,
      children: [
        _body(context, body),
        const SizedBox(height: 20),
        SoftButton(
          label: action,
          icon: Icons.refresh_rounded,
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 10),
        SoftButton(
          label: context.l10n.cancel,
          outlined: true,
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
    final s = uiScale(context);
    Widget toggle(
      IconData on,
      IconData off,
      String label,
      bool value,
      ValueChanged<bool> set,
    ) {
      // Equal thirds; a long translated label shrinks instead of overflowing.
      return Expanded(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 4 * s),
          child: Semantics(
            toggled: value,
            child: GestureDetector(
              onTap: () {
                app.tap();
                set(!value);
              },
              child: AnimatedOpacity(
                duration: const Duration(milliseconds: 160),
                opacity: value ? 1 : 0.55,
                child: TintBox(
                  color: value ? app.theme.accent : app.theme.textSoft,
                  padding: EdgeInsets.symmetric(
                    horizontal: 6 * s,
                    vertical: 11 * s,
                  ),
                  child: Column(
                    children: [
                      Icon(
                        value ? on : off,
                        size: 28 * s,
                        color: value
                            ? readableOn(app.theme.accent, app.theme.card)
                            : app.theme.textSoft,
                      ),
                      SizedBox(height: 4 * s),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 13 * s,
                            fontWeight: FontWeight.w500,
                            color: app.theme.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      children: [
        toggle(
          Icons.volume_up_rounded,
          Icons.volume_off_rounded,
          context.l10n.sound,
          p.soundOn,
          p.setSoundOn,
        ),
        toggle(
          Icons.music_note_rounded,
          Icons.music_off_rounded,
          context.l10n.music,
          p.musicOn,
          p.setMusicOn,
        ),
        toggle(
          Icons.vibration_rounded,
          Icons.mobile_off_rounded,
          context.l10n.vibrate,
          p.hapticsOn,
          p.setHapticsOn,
        ),
      ],
    );
  }
}

Future<void> showSettings(BuildContext context) async {
  final app = AppScope.read(context);
  final privacy = await app.offers.ads.privacyOptionsRequired().catchError(
    (_) => false,
  );
  if (!context.mounted) return;
  await _softDialog<void>(
    context,
    (context) => _DialogCard(
      title: context.l10n.settings,
      children: [
        const _SettingsToggles(),
        if (privacy) ...[
          const SizedBox(height: 16),
          TextButton.icon(
            onPressed: app.offers.ads.showPrivacyOptions,
            icon: const Icon(Icons.privacy_tip_outlined),
            label: Text(context.l10n.privacyOptions),
          ),
        ],
        if (app.review.canOpenStore) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: app.review.openStoreListing,
            icon: const Icon(Icons.star_rate_rounded),
            label: Text(context.l10n.rateGame),
          ),
        ],
        const SizedBox(height: 8),
        SoftButton(
          label: context.l10n.done,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    ),
  );
}

// ------------------------------------------------------------- daily reward

/// Shows the 7-day login streak and lets the player claim today's coins,
/// optionally doubled with a rewarded ad. Returns the coins claimed.
Future<int> showDailyReward(BuildContext context) async {
  final app = AppScope.read(context);
  final day = app.profile.claimableDailyDay();
  if (day == null) {
    // Already claimed today: show the streak instead.
    await _softDialog<void>(
      context,
      (context) => _DialogCard(
        title: context.l10n.dayStreak(app.profile.dailyStreak),
        peek: const Peek(mood: FaceMood.joy),
        children: [
          _body(
            context,
            context.l10n.rewardCollected(app.profile.dailyStreak % 7 + 1),
          ),
          const SizedBox(height: 18),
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
  var answered = false;
  var busy = false;

  final claimed = await _softDialog<int>(context, dismissible: false, (
    context,
  ) {
    final s = uiScale(context);
    return _DialogCard(
      title: l.dailyReward,
      peek: const Peek(mood: FaceMood.joy),
      children: [
        _body(context, l.dailyRewardHint),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6 * s,
          runSpacing: 6 * s,
          children: [for (var d = 1; d <= 7; d++) _DayTile(day: d, today: day)],
        ),
        const SizedBox(height: 20),
        SoftButton(
          label: adLabel,
          icon: Icons.play_circle_rounded,
          color: ActionColor.reward,
          onPressed: app.offers.ads.isReady
              ? () async {
                  // One tap only: a quick double tap must not claim the
                  // plain reward while the ad for the doubled one plays.
                  if (busy) return;
                  busy = true;
                  answered = true;
                  await app.offers.recordAnswer(decision, accepted: true);
                  final earned = await app.offers.watchAd();
                  final coins = await app.profile.claimDaily(
                    multiplier: earned ? 2 : 1,
                  );
                  if (context.mounted) Navigator.pop(context, coins);
                }
              : null,
        ),
        const SizedBox(height: 10),
        SoftButton(
          label: l.claimCoins(base),
          outlined: true,
          onPressed: () async {
            if (busy) return;
            busy = true;
            final coins = await app.profile.claimDaily();
            if (context.mounted) Navigator.pop(context, coins);
          },
        ),
      ],
    );
  });
  if (!answered && app.offers.ads.isReady) {
    await app.offers.recordAnswer(decision, accepted: false);
  }
  if ((claimed ?? 0) > 0) {
    app.sound.play(Sfx.levelup);
    await app.checkStatAchievements(); // 7-day streak
  }
  return claimed ?? 0;
}

/// One day of the login calendar. Day 7 is wide and golden: the big one.
class _DayTile extends StatelessWidget {
  const _DayTile({required this.day, required this.today});
  final int day;
  final int today;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    final now = day == today, past = day < today, big = day == 7;
    final color = now
        ? theme.ribbon
        : big
        ? ActionColor.reward
        : Color.lerp(theme.card, theme.accent, theme.dark ? 0.2 : 0.11)!;
    final ink = now || big ? onColor(color) : theme.text;
    return Opacity(
      opacity: past ? 0.6 : 1,
      child: Container(
        width: (big ? 128 : 60) * s,
        height: 80 * s,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(20 * s),
          boxShadow: now
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.45),
                    blurRadius: 12 * s,
                    offset: Offset(0, 5 * s),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              context.l10n.dayShort(day),
              style: TextStyle(
                fontSize: 12 * s,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
            SizedBox(height: 2 * s),
            past
                ? Icon(
                    Icons.check_circle_rounded,
                    size: 28 * s,
                    color: ActionColor.play,
                  )
                : GameIconView(
                    big ? GameIcon.gift : GameIcon.coin,
                    size: (big ? 34 : 28) * s,
                  ),
            Text(
              '${Progression.dailyRewards[day - 1]}',
              style: TextStyle(
                fontSize: 13 * s,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: ink,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------- goals

/// Today's three goals with progress bars.
Future<void> showGoals(BuildContext context) {
  final app = AppScope.read(context);
  final missions = app.profile.missions().missions;
  return _softDialog<void>(
    context,
    (context) => _DialogCard(
      title: context.l10n.todaysGoals,
      children: [
        _body(context, context.l10n.goalsHint),
        const SizedBox(height: 16),
        for (final m in missions) _MissionRow(m),
        const SizedBox(height: 8),
        SoftButton(
          label: context.l10n.ok,
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () {
            Navigator.pop(context);
            showAchievements(context);
          },
          icon: const Icon(Icons.emoji_events_rounded),
          label: Text(
            context.l10n.achievementsCount(
              app.profile.unlockedAchievements.length,
              Achievement.values.length,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MissionRow extends StatelessWidget {
  const _MissionRow(this.mission);
  final Mission mission;

  @override
  Widget build(BuildContext context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return Padding(
      padding: EdgeInsets.only(bottom: 14 * s),
      child: Row(
        children: [
          mission.done
              ? Icon(
                  Icons.check_circle_rounded,
                  color: ActionColor.play,
                  size: 32 * s,
                )
              : GameIconView(GameIcon.target, size: 32 * s),
          SizedBox(width: 10 * s),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mission.titleIn(context.l10n),
                  style: TextStyle(fontSize: 14 * s, color: theme.text),
                ),
                SizedBox(height: 4 * s),
                SoftProgress(
                  value: mission.fraction,
                  height: 10 * s,
                  color: ActionColor.play,
                ),
              ],
            ),
          ),
          SizedBox(width: 10 * s),
          GameIconView(GameIcon.coin, size: 20 * s),
          SizedBox(width: 4 * s),
          Text(
            '${mission.reward}',
            style: TextStyle(
              fontSize: 14 * s,
              fontWeight: FontWeight.w700,
              color: theme.text,
            ),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------- achievements

Future<void> showAchievements(BuildContext context) {
  final app = AppScope.read(context);
  final have = app.profile.unlockedAchievements;
  return _softDialog<void>(context, (context) {
    final theme = AppScope.of(context).theme;
    final s = uiScale(context);
    return _DialogCard(
      title: context.l10n.achievements,
      children: [
        _body(
          context,
          context.l10n.achievementsSummary(
            have.length,
            Achievement.values.length,
            Achievement.reward,
          ),
        ),
        const SizedBox(height: 14),
        for (final a in Achievement.values)
          Padding(
            padding: EdgeInsets.only(bottom: 10 * s),
            child: Row(
              children: [
                have.contains(a.id)
                    ? GameIconView(GameIcon.trophy, size: 30 * s)
                    : SizedBox(
                        width: 30 * s,
                        child: Icon(
                          Icons.lock_rounded,
                          color: theme.textSoft,
                          size: 24 * s,
                        ),
                      ),
                SizedBox(width: 10 * s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.titleIn(context.l10n),
                        style: TextStyle(
                          fontSize: 14 * s,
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
        SoftButton(
          label: context.l10n.ok,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  });
}
