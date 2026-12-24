import 'dart:convert';

import 'game_stats.dart';

/// Counts games with and without internet on the phone itself.
///
/// Google drops events that arrive more than 72 hours late, so someone who
/// stays offline for days would never show up. This summary is kept until the
/// phone is online again and then sent as one event (see [GameStats]).
class PlayLog {
  PlayLog();

  /// Games since the last report: online all the time, never, or partly.
  int on = 0, off = 0, part = 0;
  int secondsOn = 0, secondsOff = 0;

  /// Days with a game, and those of them without a single online game.
  int days = 0, daysOff = 0;

  /// Since the installation.
  int allOn = 0, allOff = 0;

  int? firstDay, _lastDay;
  bool _dayWasOff = false;

  /// One finished game, on day number [day].
  void add({required bool? online, required int seconds, required int day}) {
    if (day != _lastDay) {
      days++;
      firstDay ??= day;
      _lastDay = day;
      _dayWasOff = online == false;
      if (_dayWasOff) daysOff++;
    } else if (_dayWasOff && online != false) {
      _dayWasOff = false;
      daysOff--;
    }
    switch (online) {
      case true:
        on++;
        allOn++;
        secondsOn += seconds;
      case false:
        off++;
        allOff++;
        secondsOff += seconds;
      case null:
        part++;
        allOn++;
        secondsOn += seconds;
    }
  }

  /// Something from an earlier day is waiting.
  bool due(int today) => firstDay != null && firstDay! < today;

  Map<String, Object> report(int today) => {
    'games_online': on,
    'games_offline': off,
    'games_partly': part,
    'min_online': (secondsOn / 60).round(),
    'min_offline': (secondsOff / 60).round(),
    'days': days,
    'days_offline': daysOff,
    'days_ago': today - firstDay!,
  };

  void sent() {
    on = off = part = secondsOn = secondsOff = days = daysOff = 0;
    firstDay = _lastDay = null;
  }

  /// `new`, `online`, `mixed` or `offline`: how this player usually plays.
  String get habit {
    final all = allOn + allOff;
    if (all < 5) return 'new';
    final share = allOff / all;
    return share < 0.1 ? 'online' : (share > 0.9 ? 'offline' : 'mixed');
  }

  String save() => jsonEncode([
    on, off, part, secondsOn, secondsOff, days, daysOff, allOn, allOff, //
    firstDay, _lastDay, _dayWasOff ? 1 : 0,
  ]);

  factory PlayLog.load(String? s) {
    final log = PlayLog();
    try {
      final v = (jsonDecode(s ?? '[]') as List).cast<int?>();
      if (v.length != 12) return log;
      log
        ..on = v[0]!
        ..off = v[1]!
        ..part = v[2]!
        ..secondsOn = v[3]!
        ..secondsOff = v[4]!
        ..days = v[5]!
        ..daysOff = v[6]!
        ..allOn = v[7]!
        ..allOff = v[8]!
        ..firstDay = v[9]
        .._lastDay = v[10]
        .._dayWasOff = v[11] == 1;
    } catch (_) {
      return PlayLog();
    }
    return log;
  }
}
