import 'package:material_ui/material_ui.dart';

import '../services/game_stats.dart';

/// Marks a page or pop-up with a short name for the statistics. (Not the
/// route's own name: that would end up in the address bar on the web.)
class ScreenName extends RouteSettings {
  const ScreenName(String name) : super(arguments: name);
}

/// Tells the statistics which screen is in front.
class ScreenWatcher extends NavigatorObserver {
  ScreenWatcher(this.stats, {this.onGameLeft});
  final GameStats stats;

  /// The player has come back from a game.
  final VoidCallback? onGameLeft;

  void _front(Route<dynamic>? route, {required bool opened}) {
    final name = route?.settings.arguments;
    if (name is String) {
      stats.screen(name, opened: opened);
    } else if (route != null && route.isFirst) {
      stats.screen('home', opened: false);
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _front(route, opened: true);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _front(previousRoute, opened: false);
    if (route.settings.arguments == 'game') onGameLeft?.call();
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) =>
      _front(newRoute, opened: true);
}
