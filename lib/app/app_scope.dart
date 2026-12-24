import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/sound_service.dart';
import '../services/achievements.dart';
import '../services/cloud_save.dart';
import '../services/game_stats.dart';
import '../services/phone.dart';
import '../services/player_profile.dart';
import '../services/review_prompter.dart';
import '../services/reward_offers.dart';
import '../ui/game_theme.dart';

/// The app's long-lived services.
class AppServices {
  AppServices({
    required this.profile,
    required this.offers,
    required this.sound,
    ReviewService? review,
    CloudSave? cloud,
  }) : review = review ?? ReviewService.create(),
       cloud = cloud ?? CloudSave(profile) {
    _syncSettings();
    profile.addListener(_syncSettings);
    offers.onAd = (showing) => sound.updateMusic(adShowing: showing);
  }

  final PlayerProfile profile;
  final RewardOffers offers;
  final SoundService sound;
  GameStats get stats => offers.stats;
  final ReviewService review;
  final CloudSave cloud;

  bool _online = false;

  /// Starts the ads (with Google's consent form where it applies), the
  /// statistics and saving online. Does nothing until the terms are accepted:
  /// before that, nothing leaves the phone.
  Future<void> goOnline() async {
    if (_online || !profile.termsAccepted) return;
    _online = true;
    unawaited(cloud.start());
    final age = await Phone.ageGroup(profile.ageGroup);
    await profile.setAgeGroup(age);
    unawaited(
      offers.ads
          .init(age: age)
          .timeout(const Duration(seconds: 20))
          .catchError((Object e) => debugPrint('Ads unavailable: $e')),
    );
    if (age == AgeGroup.child) return stats.stop();
    // Statistics follow Google's answer on where consent is needed.
    await stats.start(offers.ads.consentRegion());
  }

  /// "Accept" was tapped, [after] the screen was shown.
  Future<void> acceptTerms({required Duration after}) async {
    await profile.acceptTerms();
    stats.termsAccepted(after);
    await goOnline();
  }

  /// Checks lifetime-stat achievements (Journey, gems, streak...) and pays
  /// any new ones. Returns those unlocked now.
  Future<List<Achievement>> checkStatAchievements() =>
      profile.unlock(AchievementRules.fromStats(profile.achievementStats));

  /// Asks for a Play rating if this is a good moment (see [ReviewPolicy]).
  Future<void> maybeAskForReview({required bool happyMoment}) async {
    final ask = ReviewPolicy.shouldAsk(
      happyMoment: happyMoment,
      gamesPlayed: profile.gamesPlayed,
      firstOpenAt: profile.firstOpenAt,
      lastPromptAt: profile.lastReviewPromptAt,
      now: DateTime.now(),
    );
    if (!ask) return;
    await profile.markReviewPrompted();
    stats.ratingAsked();
    await review.requestReview();
  }

  GameTheme get theme => GameTheme.byId(profile.selectedTheme);

  void _syncSettings() {
    final musicChanged = sound.musicOn != profile.musicOn;
    sound
      ..soundOn = profile.soundOn
      ..musicOn = profile.musicOn;
    if (musicChanged) sound.updateMusic();
  }

  void lightHaptic() {
    if (profile.hapticsOn) HapticFeedback.selectionClick();
  }

  void mediumHaptic() {
    if (profile.hapticsOn) HapticFeedback.mediumImpact();
  }

  void heavyHaptic() {
    if (profile.hapticsOn) HapticFeedback.heavyImpact();
  }

  /// Button tap: sound + light haptic.
  void tap() {
    sound.play(Sfx.tap);
    lightHaptic();
  }
}

/// Makes [AppServices] available to every screen, and rebuilds dependants
/// when the profile changes (coins, theme, settings...).
class AppScope extends InheritedNotifier<PlayerProfile> {
  AppScope({super.key, required this.services, required super.child})
    : super(notifier: services.profile);

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  /// Read without subscribing to changes (for callbacks).
  static AppServices read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppScope>()!.services;
}

/// Scales sizes to the screen so the layout works from small 320dp phones
/// to tablets. 1.0 = a typical 390dp-wide phone.
double uiScale(BuildContext context) {
  final size = MediaQuery.sizeOf(context);
  return (size.shortestSide / 390).clamp(0.8, 1.45);
}
