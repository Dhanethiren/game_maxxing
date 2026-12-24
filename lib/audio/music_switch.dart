import 'package:flutter/foundation.dart';

/// Decides when the background music plays: only while the game is in front, no
/// ad is showing, and the player isn't already listening to something else.
///
/// Starting and stopping take a moment on a phone. If something changes in the
/// meantime, for example the player leaves while the music is still starting,
/// [settle] goes round once more, so what counts in the end is the latest wish.
class MusicSwitch {
  MusicSwitch({
    required this.start,
    required this.pause,
    required this.othersPlay,
  });

  final Future<void> Function() start;
  final Future<void> Function() pause;

  /// Whether another app is playing right now, or the player is on the phone.
  final Future<bool> Function() othersPlay;

  bool _wanted = true, _inFront = true, _ad = false;
  bool _look = true, _others = false;
  bool _settling = false;

  /// The player's setting. Switching the music on by hand always wins over
  /// what else is playing.
  set wanted(bool on) {
    if (on && !_wanted) _others = _look = false;
    _wanted = on;
  }

  /// The player comes to the game, or leaves it.
  set inFront(bool yes) {
    _look = yes && !_inFront || _look && yes;
    _inFront = yes;
  }

  /// A full-screen ad opens or closes. Android leaves the game half open behind
  /// it, so without this the music would play on under the ad's own sound.
  set adShowing(bool yes) => _ad = yes;

  /// Brings the music to what is wanted now.
  Future<void> settle() async {
    if (_settling) return; // the round under way sees the change
    _settling = true;
    bool? done;
    while (true) {
      if (_wanted && _inFront && !_ad && _look) {
        _look = false;
        _others = await othersPlay();
        continue;
      }
      final play = _wanted && _inFront && !_ad && !_others;
      if (play == done) break;
      try {
        await (play ? start() : pause());
      } catch (e) {
        debugPrint('Music unavailable: $e');
      }
      done = play;
    }
    _settling = false;
  }
}
