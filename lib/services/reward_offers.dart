import '../ads/ad_policy.dart';
import '../ads/ad_service.dart';
import '../game/game_state.dart';
import '../game/rules.dart';
import 'game_stats.dart';
import 'pacing.dart';
import 'player_profile.dart';

/// Where in the game an optional "watch an ad for a reward" offer appears.
enum OfferPlacement {
  /// "Watch an ad to continue" after losing (at most once per game).
  revive,

  /// "Double the coins you just earned" on the game-over screen.
  doubleCoins,

  /// "Double today's login reward".
  dailyBonus,
}

/// Ways an offer can be worded. Each placement words them in its own way
/// (see the UI), e.g. for revive: quick = "Continue?", progress = "You're
/// 120 points from your best", calm = a short pause, then "Take a breath".
enum OfferVariant { quick, progress, calm }

/// An offer as it was shown, kept so the player's answer can be recorded.
class OfferDecision {
  const OfferDecision(this.placement, this.variant, this.mood, [this.pct]);

  final OfferPlacement placement;
  final OfferVariant variant;

  /// The situation it was shown in (see [RewardOffers.moodFor]).
  final int mood;

  /// How far the game had come, in percent (see [RewardOffers.stakes]).
  final int? pct;
}

/// Glue between the game, the player's profile and the ad network. The UI
/// only needs this class to run ads.
///
/// Every offer is optional and says what it gives before an ad plays. The
/// wording adapts on the device to what each player tends to accept, and a
/// player who keeps declining the revive pop-up sees it less often.
class RewardOffers {
  RewardOffers({
    required this.ads,
    required this.profile,
    Pacer? pacer,
    GameStats? stats,
    this.interstitialPolicy,
  }) : _pacer = pacer ?? Pacer(),
       stats = stats ?? GameStats(profile) {
    _pacer.load(profile.pacing);
    ads.onNews = this.stats.adNews;
    profile.forgetLegacyOfferData();
  }

  final AdService ads;
  final PlayerProfile profile;

  /// Hears when a full-screen ad opens (true) and when it is closed again.
  void Function(bool showing)? onAd;

  Future<T> _show<T>(Future<T> Function() ad) async {
    onAd?.call(true);
    try {
      return await ad();
    } finally {
      onAd?.call(false);
    }
  }

  final GameStats stats;

  /// Null: the usual limits, or those of a test.
  final InterstitialPolicy? interstitialPolicy;
  final Pacer _pacer;

  /// Two coarse facts about the moment, packed into 0..3:
  /// * bit 1: high stakes, i.e. this run is at 60%+ of the best score (in
  ///   Journey: of the level's goal);
  /// * bit 2: fresh, i.e. no rewarded ad in the last 10 minutes.
  int moodFor(GameState? game, {DateTime? now}) {
    final high = game != null && stakes(game) >= highStakes;
    final last = profile.lastAdAt;
    final fresh =
        last == null ||
        (now ?? DateTime.now()).difference(last) > const Duration(minutes: 10);
    return (high ? 1 : 0) | (fresh ? 2 : 0);
  }

  static const highStakes = 0.6;

  /// How far this run has come, 1 = the best score, or a Journey level's goal.
  double stakes(GameState game) {
    if (game.level != null) return game.goalProgress;
    final best = game.bestBefore ?? profile.bestScore;
    return best > 0 ? game.score / best : 0;
  }

  /// The wording that makes no sense right now. "So close!" is only said when
  /// it's true: far from the goal there is no such wording to choose, so
  /// nothing is learned about it either.
  int? _unfit(OfferPlacement placement, int mood) =>
      placement == OfferPlacement.revive && (mood & 1) == 0
      ? OfferVariant.progress.index
      : null;

  /// Picks the wording most likely to be accepted, with some exploration.
  OfferDecision decide(OfferPlacement placement, [GameState? game]) {
    final mood = moodFor(game);
    final style = _pacer.pick(
      placement.index,
      mood,
      skip: _unfit(placement, mood),
    );
    return OfferDecision(
      placement,
      OfferVariant.values[style],
      mood,
      game == null ? null : (100 * stakes(game)).round(),
    );
  }

  /// A long game is worth saving, whatever its score.
  static const longGame = Duration(minutes: 5);

  /// Only in a test (`second_revive`): one more revive in a Classic game that
  /// has already beaten the best score.
  bool secondRevive(GameState game) =>
      game.rules[Knob.secondRevive] >= 1 &&
      game.level == null &&
      (game.bestBefore ?? 0) >= 200 &&
      game.score > game.bestBefore!;

  /// Whether to show the revive pop-up for this game over. It always appears
  /// at high-stakes moments and after a long game; for a player who keeps
  /// declining it sits out up to two other game overs in a row.
  bool shouldOfferRevive(GameState game) {
    final mood = moodFor(game);
    final rest = _pacer.rest(
      OfferPlacement.revive.index,
      mood,
      highStakes: (mood & 1) == 1 || game.played >= longGame,
      skip: _unfit(OfferPlacement.revive, mood),
    );
    if (rest) {
      profile.savePacing(_pacer.save());
      stats.offerMissed(OfferPlacement.revive.name, 'rested');
    }
    return !rest;
  }

  /// The expected chance (0..1) that the player accepts [variant] at
  /// [placement] in [mood].
  double chance(OfferPlacement placement, OfferVariant variant, int mood) =>
      _pacer.chance(placement.index, variant.index, mood);

  /// Call once the player has answered (or ignored) the offer.
  Future<void> recordAnswer(
    OfferDecision decision, {
    required bool accepted,
  }) async {
    _pacer.learn(
      decision.placement.index,
      decision.variant.index,
      decision.mood,
      yes: accepted,
    );
    stats.offerAnswered(
      decision.placement.name,
      decision.variant.name,
      yes: accepted,
      pct: decision.pct,
    );
    await profile.savePacing(_pacer.save());
  }

  /// Shows a rewarded ad for something at [place]. Returns true if the reward
  /// should be granted.
  Future<bool> watchAd(String place) async {
    stats.adOpens(place);
    final earned = await _show(ads.showRewarded);
    stats.rewardAd(place, finished: earned);
    if (earned) await profile.onAdWatched();
    return earned;
  }

  /// Shows an interstitial if the [interstitialPolicy] allows it right now.
  /// Call only at a natural break (leaving the game-over screen).
  Future<bool> maybeShowInterstitial({required bool justSetNewBest}) async {
    final policy = interstitialPolicy ?? InterstitialPolicy.of(profile.rules);
    final allowed = policy.shouldShow(
      lifetimeGames: profile.gamesPlayed,
      gamesSinceLast: profile.gamesSinceInterstitial,
      lastInterstitialAt: profile.lastInterstitialAt,
      lastRewardedAt: profile.lastAdAt,
      shownThisSession: profile.interstitialsThisSession,
      sessionStart: profile.sessionStart,
      justSetNewBest: justSetNewBest,
      now: DateTime.now(),
    );
    if (!allowed || !ads.interstitialReady) return false;
    stats.adOpens('between_games');
    await _show(ads.showInterstitial);
    stats.fullAd();
    await profile.onInterstitialShown();
    return true;
  }
}
