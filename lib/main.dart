import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'ads/ad_service.dart';
import 'app/app_scope.dart';
import 'audio/sound_service.dart';
import 'app/screen_watcher.dart';
import 'services/cloud_save.dart';
import 'services/connection.dart';
import 'services/game_stats.dart';
import 'services/player_profile.dart';
import 'l10n/l10n.dart';
import 'services/reward_offers.dart';
import 'ui/art.dart';
import 'ui/document_screen.dart';
import 'ui/game_theme.dart';
import 'ui/home_screen.dart';
import 'ui/welcome_screen.dart';

/// The phone's clock and battery sign in [colour], straight on the game's own
/// background. Flutter's ready-made styles would also paint the phone's bar at
/// the bottom black; that one stays as it is.
SystemUiOverlayStyle _signs(Brightness colour) => SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: colour,
  // iPhones ask for the background instead.
  statusBarBrightness: colour == Brightness.dark
      ? Brightness.light
      : Brightness.dark,
);

/// Errors nobody caught. Test builds show them on screen so a problem can be
/// screenshotted; store builds only log them (players never see a stack trace,
/// except when the app can't start at all).
final ValueNotifier<List<String>> uncaughtErrors = ValueNotifier([]);

void _report(Object error, StackTrace? stack) {
  final lines = '$stack'.split('\n').take(8).join('\n');
  if (!kReleaseMode) {
    uncaughtErrors.value = [...uncaughtErrors.value, '$error\n$lines'];
  }
  debugPrint('Uncaught: $error\n$stack');
  _stats?.crash(error, stack);
}

/// Set once the game has started, for crash reports.
GameStats? _stats;

void main() {
  runZonedGuarded(() {
    WidgetsFlutterBinding.ensureInitialized();
    FlutterError.onError = (details) {
      FlutterError.presentError(details);
      _report(details.exception, details.stack);
    };
    addFontLicences();
    // Draw something straight away. Everything that can fail loads after.
    runApp(const BloxApp());
  }, _report);
}

class BloxApp extends StatefulWidget {
  const BloxApp({super.key, this.services});

  /// Injected in tests.
  final AppServices? services;

  @override
  State<BloxApp> createState() => _BloxAppState();
}

class _BloxAppState extends State<BloxApp> {
  AppServices? _services;
  String? _bootError;
  AppLifecycleListener? _lifecycle;
  ScreenWatcher? _watcher;

  @override
  void initState() {
    super.initState();
    _services = widget.services;
    if (_services == null) _boot();
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    final pictures = Art.load();
    try {
      // Phones play in portrait. Tablets and foldables may rotate: Play ranks
      // apps that meet its large-screen quality guidelines (both orientations,
      // no letterboxing) higher on those devices, and the game has a
      // landscape layout for them.
      final view = WidgetsBinding.instance.platformDispatcher.views.first;
      final shortest = view.physicalSize.shortestSide / view.devicePixelRatio;
      if (shortest < 600) {
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
        ]);
      }
    } catch (e, s) {
      _report(e, s);
    }

    PlayerProfile profile;
    try {
      profile = await PlayerProfile.load().timeout(const Duration(seconds: 5));
    } catch (e, s) {
      // Storage failed: keep playing with an in-memory store (progress won't
      // be saved this session) rather than not starting at all.
      _report('Storage unavailable: $e', s);
      profile = PlayerProfile(MemoryStore());
    }

    // The pictures take a moment; never wait long for them.
    await pictures.timeout(const Duration(seconds: 2), onTimeout: () {});

    try {
      final sound = SoundService.create();
      final stats = _stats = GameStats(
        profile,
        sink: StatsSink.create(),
        connection: Connection.create(),
      );
      final services = AppServices(
        profile: profile,
        offers: RewardOffers(
          ads: AdService.create(),
          profile: profile,
          stats: stats,
        ),
        sound: sound,
        cloud: CloudSave(profile, store: CloudStore.create(), stats: stats),
      );
      if (mounted) setState(() => _services = services);

      // Music pauses when the app goes to the background.
      _lifecycle = AppLifecycleListener(
        onResume: () {
          sound.updateMusic(inFront: true);
          profile.onReturn();
          stats.back();
          services.cloud.sync();
        },
        onPause: () {
          sound.updateMusic(inFront: false);
          stats.leave();
          profile.onLeave();
          services.cloud.sync(always: true);
        },
      );
      SchedulerBinding.instance.addTimingsCallback(
        (times) => stats.frames([
          for (final t in times)
            t.buildDuration > t.rasterDuration
                ? t.buildDuration
                : t.rasterDuration,
        ]),
      );
      unawaited(sound.init());
      // Ads (and the consent form) and statistics start after the first frame
      // is on screen, and only if the terms are accepted.
      WidgetsBinding.instance.addPostFrameCallback((_) => services.goOnline());
    } catch (e, s) {
      _report(e, s);
      if (mounted) setState(() => _bootError = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = _services;
    if (services == null) {
      final theme = GameTheme.all.first;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme.toThemeData(),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: L10n.supportedLocales,
        home: Scaffold(
          body: DecoratedBox(
            decoration: theme.background,
            child: Center(
              child: _bootError == null
                  ? CircularProgressIndicator(color: theme.accent)
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Builder(
                        builder: (context) => Text(
                          '${context.l10n.couldNotStart}\n\n$_bootError',
                        ),
                      ),
                    ),
            ),
          ),
        ),
      );
    }
    return AppScope(
      services: services,
      child: Builder(
        builder: (context) {
          final theme = AppScope.of(context).theme;
          return MaterialApp(
            onGenerateTitle: (context) => context.l10n.appTitle,
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: L10n.supportedLocales,
            debugShowCheckedModeBanner: false,
            navigatorObservers: [
              _watcher ??= ScreenWatcher(
                services.stats,
                onGameLeft: services.cloud.sync,
              ),
            ],
            theme: theme.toThemeData(),
            // The clock and the battery sign stay readable on every screen,
            // also after the white pages of the terms (DocumentScreen).
            builder: (context, child) => AnnotatedRegion(
              value: _signs(theme.dark ? Brightness.light : Brightness.dark),
              child: MediaQuery.withClampedTextScaling(
                // Large system fonts are respected, but capped so the board
                // and buttons still fit on small phones.
                maxScaleFactor: 1.25,
                child: Stack(
                  children: [
                    ?child,
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _ErrorBanner(),
                    ),
                  ],
                ),
              ),
            ),
            home: const _Start(),
          );
        },
      ),
    );
  }
}

/// Nobody gets past the terms without accepting them.
class _Start extends StatelessWidget {
  const _Start();

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
    duration: const Duration(milliseconds: 350),
    child: AppScope.of(context).profile.termsAccepted
        ? const HomeScreen()
        : const WelcomeScreen(),
  );
}

/// Small dismissible panel listing uncaught errors, if any.
class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>>(
      valueListenable: uncaughtErrors,
      builder: (context, errors, _) {
        if (errors.isEmpty) return const SizedBox.shrink();
        return Material(
          color: const Color(0xF2FFF4F4),
          child: SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 220),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          context.l10n.somethingWrong,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => uncaughtErrors.value = [],
                      ),
                    ],
                  ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      child: SelectableText(
                        errors.join('\n\n'),
                        style: const TextStyle(fontSize: 10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
