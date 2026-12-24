import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

/// One version of the saved progress, as it is written online (JSON).
typedef Save = Map<String, dynamic>;

/// What is saved online, and how two phones are brought together without
/// losing anything and without asking the player to choose.
///
/// A save is a tree that [join] can bring together with any other one. The
/// order doesn't matter, and doing it twice changes nothing:
///
/// * a map has the keys of both,
/// * a number is the higher of the two (records, levels, stars),
/// * a list `[n, value]` is a value with its version, and the latest counts.
///
/// What adds up (coins, games...) is kept for each phone, and a phone only
/// ever writes its own part. So nothing is lost or counted twice, however
/// often and in whatever order the phones save, with or without internet.
///
/// Settings, statistics, ad limits and today's missions stay on the phone.
abstract final class SavedProgress {
  /// Raise this only when older versions of the game would misread a save.
  static const version = 1;

  static const _adding = [
    'coins',
    'xp',
    'gamesPlayed',
    'playedSeconds',
    'lifetimeLines',
    'lifetimeGems',
  ];
  static const _records = ['bestScore', 'journeyLevel'];
  static const _collections = ['ownedThemes', 'achievements'];

  /// There is only one of each. Whoever changed it last decides.
  static const _single = [
    'theme',
    'usualScore',
    'poorGames',
    'journeyStreak',
    'dailyDay',
    'dailyStreak',
    _game,
    _level,
  ];

  /// The unfinished Classic game, and the unfinished Journey level (stored on
  /// the phone with its number).
  static const _game = 'savedGame', _level = 'savedLevel';

  /// More than there will ever be versions of one thing.
  static const _many = 1000000;

  static dynamic join(dynamic a, dynamic b) {
    if (a is Map && b is Map) {
      return <String, dynamic>{
        // Sorted, so that equal saves are also written the same way.
        for (final k in <String>{...a.keys, ...b.keys}.toList()..sort())
          k: join(a[k], b[k]),
      };
    }
    if (a is List && b is List) {
      final order = (a.first as int).compareTo(b.first as int);
      return order == 0 ? [a.first, join(a.last, b.last)] : (order > 0 ? a : b);
    }
    if (a is num && b is num) return max(a, b);
    if (a is String && b is String) {
      // Only if two phones changed the same thing at the same time.
      final further = _reached(a).compareTo(_reached(b));
      return (further == 0 ? a.compareTo(b) : further) > 0 ? a : b;
    }
    return a ?? b;
  }

  /// The save after everything that has happened on this phone, [me], since
  /// [known], the last save it has seen. [online] is what is saved now, and
  /// [phone] reads the phone's memory.
  static Save update(
    Object? Function(String key) phone, {
    required String me,
    required Save known,
    required Save online,
  }) {
    final all = join(known, online) as Save;
    int count(String key) => phone(key) as int? ?? 0;

    final parts = {...?all['parts'] as Map?};
    final others = {...?known['parts'] as Map?}..remove(me);
    final mine = {
      for (final k in _adding) k: count(k) - _total(others.values, k),
    };
    final before = parts[me] as List?;
    if (before == null
        ? mine.values.any((v) => v != 0)
        : !mapEquals((before.last as Map).cast<String, int>(), mine)) {
      parts[me] = [(before?.first as int? ?? 0) + 1, mine];
    }

    final level = max(1, count('journeyLevel'));
    final single = {...?all['single'] as Map?};
    for (final key in _single) {
      // Of the unfinished levels only the latest one counts: its versions
      // start with its number.
      final start = key == _level ? level * _many : 0;
      List? of(Save save) {
        final it = (save['single'] as Map?)?[key] as List?;
        return it == null || (it.first as int) < start ? null : it;
      }

      final value = phone(key == _level ? '$_level$level' : key);
      final was = of(known), now = of(all);
      if (value == was?.last) continue; // nothing new from this phone
      final latest = now?.first as int? ?? start;
      if (latest >= start + _many) continue; // the others are levels ahead
      // Changed on another phone as well: that one was first and stays, unless
      // the unfinished game on this phone has come further.
      final elsewhere = now?.first != was?.first;
      if (elsewhere && _reached(value) <= _reached(now?.last)) continue;
      single[key] = [latest + 1, value];
    }

    final save = {
      ...join(all, {
        'top': {
          for (final k in _records) k: count(k),
          if (phone('tutorialDone') == true) 'tutorialDone': 1,
          'stars': _read(phone('journeyStars')),
        },
        'have': {
          for (final k in _collections)
            k: {
              for (final id in '${phone(k) ?? ''}'.split(','))
                if (id.isNotEmpty) id: 1,
            },
        },
      }) as Save,
      'v': version,
      'parts': parts,
      'single': single,
    };
    return join(save, save) as Save; // sorts all of it
  }

  /// What the phone's memory holds once it has taken over [save]. Null: gone.
  static Map<String, Object?> memory(Save save) {
    final parts = _parts(save);
    final top = save['top'] as Map? ?? {}, have = save['have'] as Map? ?? {};
    final single = save['single'] as Map? ?? {};
    Object? one(String key) => (single[key] as List?)?.last;
    final level = max(1, top['journeyLevel'] as int? ?? 1);
    final unfinished = (single[_level] as List?)?.first as int? ?? 0;
    return {
      // Two phones without internet can spend the same coins twice. Then the
      // bill is forgotten.
      for (final k in _adding) k: max(0, _total(parts, k)),
      'bestScore': top['bestScore'] ?? 0,
      'journeyLevel': level,
      'journeyStars': jsonEncode(top['stars'] ?? {}),
      if (top['tutorialDone'] == 1) 'tutorialDone': true,
      for (final k in _collections)
        if (have[k] case final Map ids when ids.isNotEmpty)
          k: ids.keys.join(','),
      for (final k in _single)
        if (k != _level && one(k) != null) k: one(k),
      if (single.containsKey(_game)) _game: one(_game),
      if (unfinished ~/ _many == level) '$_level$level': one(_level),
    };
  }

  /// A phone without any progress, [level] being where it was in the Journey.
  static Map<String, Object?> nothing(int level) => {
    for (final k in [..._adding, ..._records, ..._collections, ..._single])
      k: null,
    'journeyStars': null,
    for (var n = 1; n <= level; n++) '$_level$n': null,
  };

  /// A player who hasn't done anything yet.
  static bool isEmpty(Save save) =>
      _parts(save).isEmpty && (save['single'] as Map? ?? {}).isEmpty;

  /// How long the player has played, on all phones together.
  static Duration played(Save save) =>
      Duration(seconds: _total(_parts(save), 'playedSeconds'));

  static Iterable<dynamic> _parts(Save save) =>
      (save['parts'] as Map? ?? {}).values;

  static int _total(Iterable<dynamic> parts, String key) =>
      parts.fold(0, (sum, part) => sum + ((part.last[key] as int?) ?? 0));

  static Save _read(Object? json) {
    try {
      return jsonDecode(json as String? ?? '{}') as Save;
    } catch (_) {
      return {};
    }
  }

  /// How far an unfinished game has come. 0 for anything else.
  static int _reached(Object? value) => value is String && value.startsWith('{')
      ? 1 + (_read(value)['score'] as int? ?? 0)
      : 0;
}
