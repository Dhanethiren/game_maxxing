import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:blox/ads/ad_service.dart';
import 'package:blox/audio/music_switch.dart';
import 'package:blox/audio/sound_service.dart';
import 'package:blox/services/player_profile.dart';
import 'package:blox/services/reward_offers.dart';
import 'package:flutter_test/flutter_test.dart';

/// A phone that takes a moment to start or stop the music.
class FakePhone {
  final log = <String>[];
  bool others = false, playing = false;
  Completer<void>? slow;

  late final music = MusicSwitch(
    start: () async {
      await slow?.future;
      log.add('start');
      playing = true;
    },
    pause: () async {
      log.add('pause');
      playing = false;
    },
    othersPlay: () async {
      log.add('look');
      return others;
    },
  );
}

void main() {
  test('Android plays the game as a game, never as a ringtone', () {
    // A ringtone comes out of the headphones and the phone at the same time,
    // and not at all while the phone is on vibrate.
    final android = AudioplayersSoundService.phone.android;
    expect(android.usageType, AndroidUsageType.game);
    // The player's own music plays on.
    expect(android.audioFocus, AndroidAudioFocus.none);
    expect(android.isSpeakerphoneOn, isFalse);
    // iPhone: the mute switch silences the game.
    final ios = AudioplayersSoundService.phone.iOS;
    expect(ios.category, AVAudioSessionCategory.ambient);
    expect(ios.options, isEmpty);
  });

  test('the music plays while the game is in front', () async {
    final p = FakePhone();
    await p.music.settle();
    expect(p.playing, isTrue);
    p.music.inFront = false;
    await p.music.settle();
    expect(p.playing, isFalse);
    p.music.inFront = true;
    await p.music.settle();
    expect(p.playing, isTrue);
    p.music.wanted = false;
    await p.music.settle();
    expect(p.playing, isFalse);
  });

  test('leaving while the music still starts leaves it silent', () async {
    final p = FakePhone()..slow = Completer();
    final first = p.music.settle();
    await pumpEventQueue();
    p.music.inFront = false;
    unawaited(p.music.settle());
    p.slow!.complete();
    await first;
    await pumpEventQueue();
    expect(p.log, ['look', 'start', 'pause']);
    expect(p.playing, isFalse);
  });

  test('an ad is never accompanied by the game music', () async {
    final p = FakePhone();
    await p.music.settle();
    p.music.adShowing = true;
    await p.music.settle();
    expect(p.playing, isFalse);
    // Leaving and coming back while the ad is still there changes nothing.
    p.music.inFront = false;
    await p.music.settle();
    p.music.inFront = true;
    await p.music.settle();
    expect(p.playing, isFalse);
    p.music.adShowing = false;
    await p.music.settle();
    expect(p.playing, isTrue);
  });

  test('the player already listens to music: only one of the two', () async {
    final p = FakePhone()..others = true;
    await p.music.settle();
    expect(p.playing, isFalse);
    // An ad, or the same again, is no reason to start either.
    p.music.adShowing = true;
    await p.music.settle();
    p.music.adShowing = false;
    p.music.wanted = true;
    await p.music.settle();
    expect(p.playing, isFalse);
    // Switched off and on by hand: then they want ours.
    p.music.wanted = false;
    await p.music.settle();
    p.music.wanted = true;
    await p.music.settle();
    expect(p.playing, isTrue);
    // Back in the game after a while, and the other music has stopped.
    final q = FakePhone()..others = true;
    await q.music.settle();
    q.music.inFront = false;
    await q.music.settle();
    q.others = false;
    q.music.inFront = true;
    await q.music.settle();
    expect(q.playing, isTrue);
  });

  test('every ad tells the music, also one that fails', () async {
    final heard = <bool>[];
    final ads = SimulatedAdService(delay: Duration.zero);
    final offers = RewardOffers(ads: ads, profile: PlayerProfile(MemoryStore()))
      ..onAd = heard.add;
    await offers.watchAd('revive');
    expect(heard, [true, false]);
    ads.earns = false;
    await offers.watchAd('revive');
    expect(heard, [true, false, true, false]);
  });
}
