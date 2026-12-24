import 'dart:math';

import 'package:blox/ads/ad_service.dart';
import 'package:blox/game/game_state.dart';
import 'package:blox/main.dart';
import 'package:blox/services/connection.dart';
import 'package:blox/services/play_log.dart';
import 'package:blox/ui/themes_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'game_stats_test.dart' show make, services;
import 'lifecycle_test.dart' show settle;
import 'widget_test.dart' show setScreen;

GameState finished({int minutes = 2}) => GameState(random: Random(1))
  ..score = 500
  ..movesMade = 40
  ..played = Duration(minutes: minutes);

void main() {
  group('playing without internet', () {
    test('a week offline is told once the phone is online again', () async {
      final net = Connection(Net.none);
      var now = DateTime(2027, 1, 28, 20); // across the end of a month
      final (stats, sink, profile) = make(connection: net, now: () => now);
      await stats.start(Future.value(false));
      for (var day = 0; day < 7; day++) {
        for (var i = 0; i < 3; i++) {
          final g = finished();
          stats.gameStart(g, saved: false);
          stats.gameEnd(g, 'lost');
        }
        now = DateTime(now.year, now.month, now.day + 1, 20);
      }
      expect(sink.of('play_report'), isEmpty, reason: 'still offline');
      expect(sink.of('game_end').last['online'], 'no');

      net.value = Net.wifi;
      final r = sink.of('play_report').single;
      expect(r['games_offline'], 21);
      expect(r['games_online'], 0);
      expect(r['min_offline'], 42);
      expect(r['days'], 7);
      expect(r['days_offline'], 7);
      expect(r['days_ago'], 7);
      expect(r['habit'], 'offline');

      // Told once, also after a restart.
      net.value = Net.none;
      net.value = Net.mobile;
      expect(sink.of('play_report'), hasLength(1));
      expect(PlayLog.load(profile.playLog).due(99999999), isFalse);
      expect(PlayLog.load(profile.playLog).habit, 'offline');
      sink.expectValid();
    });

    test('online players report once a day', () async {
      var now = DateTime(2027, 3, 1, 9);
      final (stats, sink, _) = make(
        connection: Connection(Net.wifi),
        now: () => now,
      );
      await stats.start(Future.value(false));
      void play() {
        stats.gameStart(finished(), saved: false);
        stats.gameEnd(finished(), 'lost');
      }

      play();
      play();
      stats.leave();
      stats.back();
      expect(sink.of('play_report'), isEmpty);
      now = now.add(const Duration(days: 1));
      stats.leave();
      stats.back();
      expect(sink.of('play_report').single['games_online'], 2);
      expect(sink.of('play_report').single['days_offline'], 0);
    });

    test('switching the internet off in a game, right after an ad', () async {
      final net = Connection(Net.mobile);
      var now = DateTime(2027, 1, 1);
      final (stats, sink, _) = make(connection: net, now: () => now);
      await stats.start(Future.value(false));
      stats.adOpens('between_games');
      now = now.add(const Duration(seconds: 15));
      stats.fullAd();
      stats.screen('game', opened: true);
      stats.gameStart(finished(), saved: false);
      now = now.add(const Duration(seconds: 8));
      net.value = Net.none;
      expect(sink.of('net_change').single, {
        'online': 0,
        'where': 'game',
        'last_ad': 'full',
        'ad_ago_s': 8,
      });
      stats.gameEnd(finished(), 'lost');
      expect(sink.of('game_end').single['online'], 'partly');
      expect(sink.of('full_ad').single['seconds'], 15);
      // From Wi-Fi to mobile is no news.
      net.value = Net.wifi;
      net.value = Net.mobile;
      expect(sink.of('net_change'), hasLength(2));
    });

    test('habits', () {
      PlayLog log(int on, int off) => PlayLog()
        ..allOn = on
        ..allOff = off;
      expect(log(3, 1).habit, 'new');
      expect(log(20, 1).habit, 'online');
      expect(log(10, 10).habit, 'mixed');
      expect(log(1, 30).habit, 'offline');
      expect(PlayLog.load('broken').habit, 'new');
      expect(PlayLog.load(log(1, 30).save()).habit, 'offline');
    });

    test('nothing is counted before a yes, and a no forgets it', () async {
      final (stats, sink, profile) = make(connection: Connection(Net.none));
      await stats.start(Future.value(true));
      stats.gameStart(finished(), saved: false);
      stats.gameEnd(finished(), 'lost');
      expect(profile.playLog, isNull);
      await stats.choose(true);
      stats.gameStart(finished(), saved: false);
      stats.gameEnd(finished(), 'lost');
      expect(profile.playLog, isNotNull);
      await stats.choose(false);
      expect(profile.playLog, isNull);
      final before = sink.events.length;
      stats
        ..leave()
        ..back()
        ..setting('sound', on: false)
        ..adNews(const AdLoad(AdKind.full, 'ok', 1));
      expect(sink.events, hasLength(before));
    });
  });

  group('ads', () {
    test('loading: only changes are told, and blocked ads show', () async {
      final net = Connection(Net.wifi);
      final (stats, sink, _) = make(connection: net);
      await stats.start(Future.value(false));
      for (var i = 0; i < 6; i++) {
        stats.adNews(const AdLoad(AdKind.reward, 'network', 3));
      }
      final f = sink.of('ad_load').single;
      expect(f['result'], 'network');
      expect(f['net'], 'wifi', reason: 'online, but Google not reached');
      net.value = Net.none;
      stats.adNews(const AdLoad(AdKind.reward, 'network', 0));
      stats.adNews(const AdLoad(AdKind.full, 'no_fill', 0));
      net.value = Net.wifi;
      stats.adNews(const AdLoad(AdKind.reward, 'ok', 2));
      expect(sink.of('ad_load'), hasLength(4));
    });

    test('error codes on both systems', () {
      expect(AdLoad.reason(2, ios: false), 'network');
      expect(AdLoad.reason(2, ios: true), 'network');
      expect(AdLoad.reason(3, ios: false), 'no_fill');
      expect(AdLoad.reason(1, ios: true), 'no_fill');
      expect(AdLoad.reason(0, ios: false), 'other');
    });

    test('value and length belong to the place', () async {
      final ads = SimulatedAdService(delay: Duration.zero);
      final (app, sink) = services(ads: ads);
      await app.stats.start(Future.value(false));
      final watched = app.offers.watchAd('spin');
      ads.onNews!(const AdValue(AdKind.reward, 0.0042, 'USD', 'estimated'));
      app.stats.leave(); // the ad covers the game: not a leaving player
      await watched;
      expect(sink.of('ad_value').single, {
        'kind': 'reward',
        'place': 'spin',
        'value': 0.0042,
        'currency': 'USD',
        'precision': 'estimated',
      });
      expect(sink.of('app_left'), isEmpty);
      expect(sink.of('reward_ad').single['seconds'], isA<int>());
      expect(app.profile.adsWatched, 1);
      app.stats.leave();
      expect(sink.of('app_left').single['last_ad'], 'reward');
      sink.expectValid();
    });
  });

  test('groups change only when they change', () async {
    final (stats, sink, profile) = make(stored: {'gamesPlayed': 30});
    await stats.start(Future.value(false));
    expect(sink.groups['games_played'], '20-99');
    expect(sink.groups['ads_watched'], '0');
    expect(sink.groups['music'], 'on');
    await profile.setMusicOn(false);
    stats.setting('music', on: false);
    expect(sink.groups['music'], 'off');
    expect(sink.of('setting').single, {'name': 'music', 'on': 0});
    sink.expectValid();
  });

  test('choppy pictures are counted in a game only', () async {
    final (stats, sink, _) = make();
    await stats.start(Future.value(false));
    stats.frames(List.filled(500, const Duration(milliseconds: 90)));
    stats.screen('game', opened: true);
    stats.gameStart(finished(), saved: false);
    stats.frames(List.filled(75, const Duration(milliseconds: 5)));
    stats.frames(List.filled(25, const Duration(milliseconds: 30)));
    stats.gameEnd(finished(), 'lost');
    expect(sink.of('game_end').single['slow_pct'], 25);
  });

  testWidgets('which screens are opened, and where a player leaves', (
    tester,
  ) async {
    setScreen(tester, const Size(390, 844));
    final (app, sink) = services(
      stored: {'tutorialDone': true},
      connection: Connection(Net.wifi),
    );
    await app.stats.start(Future.value(false));
    await tester.pumpWidget(BloxApp(services: app));
    await settle(tester);
    await tester.tap(find.text('Themes'));
    await settle(tester);
    app.stats.leave();
    Navigator.of(tester.element(find.byType(ThemesScreen))).pop();
    await settle(tester);
    app.stats.leave();
    await tester.tap(find.text('Goals'));
    await settle(tester);
    Navigator.of(tester.element(find.text('Goals').last)).pop();
    await settle(tester);
    await tester.tap(find.text('Classic'));
    await settle(tester);
    app.stats.leave();
    expect([for (final e in sink.of('screen')) e['name']], ['themes', 'goals']);
    expect(
      [for (final e in sink.of('app_left')) e['where']],
      ['themes', 'home', 'game'],
    );
    final start = sink.of('game_start').single;
    expect(start['net'], 'wifi');
    expect(start['day'], 0);
    sink.expectValid();
    await tester.pumpWidget(const SizedBox());
  });

  test('a full Classic game stays within 25 facts', () async {
    final (stats, sink, _) = make(connection: Connection(Net.wifi));
    await stats.start(Future.value(false));
    stats.screen('game', opened: true);
    stats.gameStart(finished(), saved: false);
    stats.frames(List.filled(100, Duration.zero));
    stats.gameEnd(finished(), 'lost');
    expect(sink.of('game_end').single.length, greaterThan(20));
    sink.expectValid();
  });
}
