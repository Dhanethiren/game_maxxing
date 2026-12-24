import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import 'game_stats.dart';
import 'player_profile.dart';
import 'saved_progress.dart';

/// Keeps the player's progress in their own Google account (Saved Games in
/// Google Play Games), so that it goes on on another phone. What is saved, and
/// how two phones are brought together: [SavedProgress].
///
/// Nothing starts before the terms are accepted, and nothing here may ever be
/// felt in the game: without internet, without Google or without an answer the
/// progress simply stays on the phone, as always.
class CloudSave extends ChangeNotifier {
  CloudSave(
    this.profile, {
    this._store,
    this._stats,
    this._now = DateTime.now,
  }) {
    // The game was closed in the middle of taking over a save: finish it.
    if (_memory case final m when m.containsKey('taking')) _take(m);
  }

  final PlayerProfile profile;
  final CloudStore? _store;
  final GameStats? _stats;
  final DateTime Function() _now;

  /// Names this installation; null while there is nowhere to save to.
  String? _mark;
  bool _connected = false;
  DateTime? _savedAt;

  /// There is somewhere to save to, so the player has something to decide.
  bool get available => _mark != null;

  /// The progress is in the player's Google account.
  bool get saved => _connected && _savedAt != null;

  /// Google's advice: every few minutes, not at every move.
  static const _pause = Duration(minutes: 3);

  /// Once the terms are accepted. Players who use Google Play Games already
  /// are signed in by Google itself.
  Future<void> start() async {
    try {
      final found = await _store?.start();
      if (found == null) return;
      _mark = found.mark;
      _connected = found.connected;
      notifyListeners();
      if (!_connected) return;
      _stats?.cloud('ready');
      await sync(always: true);
    } catch (e) {
      debugPrint('Cloud save: $e');
    }
  }

  /// The player wants to connect. True if the progress is saved now.
  Future<bool> connect() async {
    try {
      _connected = await _store!.connect();
    } catch (e) {
      debugPrint('Cloud save: $e');
      _connected = false;
    }
    await sync(always: true);
    notifyListeners();
    _stats?.cloud(saved ? 'yes' : 'failed');
    return saved;
  }

  /// Brings the phone and the save together. [always]: even if that was only a
  /// moment ago, because the player is leaving.
  Future<void> sync({bool always = false}) async {
    if (!_connected) return;
    final last = _savedAt;
    if (!always && last != null && _now().difference(last) < _pause) return;
    _again |= always;
    await (_running ??= _run().whenComplete(() => _running = null));
  }

  Future<void>? _running;

  /// Something may have changed while [_run] was at work.
  bool _again = false;

  Future<void> _run() async {
    do {
      _again = false;
      try {
        _savedAt = await _sync(_store!) ? _now() : null;
      } catch (e) {
        debugPrint('Cloud save: $e');
        _savedAt = null;
      }
    } while (_again && saved);
    notifyListeners();
  }

  Future<bool> _sync(CloudStore store) async {
    final who = await store.player();
    var found = await store.open();
    for (var tries = 0; tries < 5; tries++) {
      var online = <String, dynamic>{};
      for (final text in found) {
        online = SavedProgress.join(online, jsonDecode(text) as Save) as Save;
      }
      if ((online['v'] as int? ?? 0) > SavedProgress.version) {
        // Written by a newer version of the game: hands off.
        await store.close();
        return false;
      }
      final save = _merge(who, online), text = jsonEncode(save);
      if (found.length == 1 && found.single == text) {
        await store.close();
        return true;
      }
      if (found.isEmpty && SavedProgress.isEmpty(save)) {
        await store.close();
        return true;
      }
      final more = await store.save(
        text,
        about: _about,
        played: SavedProgress.played(save),
      );
      if (more == null) return true;
      found = more;
    }
    return false;
  }

  /// Stands beside the save in Google's own lists.
  String get _about {
    final here = PlatformDispatcher.instance.locale;
    final l = lookupL10n(
      L10n.delegate.isSupported(here) ? here : const Locale('en'),
    );
    return '${l.levelLabel(profile.journeyLevel)} · '
        '${l.summaryBest(profile.bestScore)}';
  }

  // ------------------------------------------------------------ on this phone
  Save get _memory {
    try {
      return jsonDecode(profile.cloudMemory ?? '{}') as Save;
    } catch (_) {
      return {};
    }
  }

  /// Brings this phone together with [online], the save of player [who], and
  /// returns what belongs online now. All in one go: nothing the player does
  /// can fall in between.
  Save _merge(String who, Save online) {
    final m = _memory;
    // A backup of this game on another phone is a phone of its own.
    final me = m['mark'] == _mark ? m['me'] as String : _newName();
    final accounts = {...?m['accounts'] as Map?};
    var known = m['save'] as Save? ?? {};

    // Another Google account than last time: what is on the phone belongs to
    // the first one and waits for its return.
    final other = m['who'] != null && m['who'] != who;
    if (other) {
      accounts['${m['who']}'] = SavedProgress.update(
        profile.read,
        me: me,
        known: known,
        online: known,
      );
      known = accounts.remove(who) as Save? ?? {};
    }
    // Its own progress takes over. If there is none yet, the player keeps
    // playing with what is here.
    final takesOver = other && (known.isNotEmpty || online.isNotEmpty);
    final save = takesOver
        ? SavedProgress.join(known, online) as Save
        : SavedProgress.update(
            profile.read,
            me: me,
            known: known,
            online: online,
          );
    final values = {
      if (takesOver) ...SavedProgress.nothing(profile.journeyLevel),
      ...SavedProgress.memory(save),
    };

    final before = (profile.xp, profile.bestScore, profile.journeyLevel);
    final after = (values['xp'], values['bestScore'], values['journeyLevel']);
    if (takesOver || known.isEmpty && before != after) {
      _welcome = true;
      _stats?.cloud('loaded');
    }
    _swapped |= values.entries.any(
      (e) => e.key.startsWith('saved') && profile.read(e.key) != e.value,
    );

    _take({
      'mark': _mark,
      'me': me,
      'who': who,
      'save': save,
      'accounts': accounts,
      'taking': values,
    });
    return save;
  }

  /// Written down first and then done, so it is always finished (see the
  /// constructor) and nothing is ever counted twice.
  void _take(Save memory) {
    profile.saveCloudMemory(jsonEncode(memory));
    final values = memory.remove('taking') as Map;
    profile.restore(values.cast());
    profile.saveCloudMemory(jsonEncode(memory));
  }

  static String _newName() =>
      Random.secure().nextInt(0x7fffffff).toRadixString(36);

  // ---------------------------------------------------------------- the player
  bool _welcome = false, _swapped = false;

  /// True once after progress from another phone has arrived that the player
  /// should hear about: when it comes for the first time, or when the game
  /// they have in front of them ([playing]) went on elsewhere.
  bool takeNews({required bool playing}) {
    final news = _welcome || (_swapped && playing);
    _welcome = _swapped = false;
    return news;
  }

  /// A good moment to remind the player: after a game, when they have something
  /// to lose by now. Once, and once more much later.
  bool get shouldRemind =>
      available &&
      !_connected &&
      profile.gamesThisSession > 0 &&
      _stats?.online != false &&
      switch (profile.cloudReminders) {
        0 => profile.gamesPlayed >= 3,
        1 => profile.gamesPlayed >= 25,
        _ => false,
      };

  void reminded() {
    unawaited(profile.addCloudReminder());
    _stats?.cloud('asked');
  }

  void declined() => _stats?.cloud('no');
}

/// Where the progress goes. The game only talks to [CloudSave].
abstract class CloudStore {
  /// Null if this build has nowhere to save to. `mark` names this installation
  /// and never moves to another phone.
  Future<({String mark, bool connected})?> start();

  /// Google asks the player. False if they said no.
  Future<bool> connect();

  /// Whose progress it is. This never leaves the phone.
  Future<String> player();

  /// The save: none yet (empty), one, or two if two phones saved at once.
  Future<List<String>> open();

  /// Puts [text] in the place of what was opened. Null when that is done,
  /// otherwise what is there now, to look at once more.
  Future<List<String>?> save(
    String text, {
    required String about,
    required Duration played,
  });

  Future<void> close();

  static CloudStore? create() =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? _PlayGames()
      : null;
}

/// The other side is CloudSave.kt.
class _PlayGames implements CloudStore {
  static const _channel = MethodChannel('blox/cloud');

  static Future<T?> _ask<T>(String what, [Object? facts]) =>
      _channel.invokeMethod<T>(what, facts).timeout(const Duration(minutes: 1));

  static List<String>? _texts(List<Object?>? found) => found == null
      ? null
      : [
          for (final data in found.cast<Uint8List>())
            if (data.isNotEmpty) utf8.decode(data),
        ];

  @override
  Future<({String mark, bool connected})?> start() async {
    final found = await _ask<Map<Object?, Object?>>('start');
    if (found == null) return null;
    return (
      mark: found['mark']! as String,
      connected: found['connected']! as bool,
    );
  }

  /// Without a time limit: the player may be choosing an account.
  @override
  Future<bool> connect() async =>
      await _channel.invokeMethod<bool>('connect') ?? false;

  @override
  Future<String> player() async => (await _ask<String>('player'))!;

  @override
  Future<List<String>> open() async =>
      _texts(await _ask<List<Object?>>('open'))!;

  @override
  Future<List<String>?> save(
    String text, {
    required String about,
    required Duration played,
  }) async => _texts(
    await _ask<List<Object?>>('save', {
      'data': utf8.encode(text),
      'about': about,
      'played': played.inMilliseconds,
    }),
  );

  @override
  Future<void> close() => _ask<void>('close');
}
