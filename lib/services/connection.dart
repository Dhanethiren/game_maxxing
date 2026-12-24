import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

/// How the phone is connected. Only this one word is used, never the name of
/// a network or an address.
enum Net { wifi, mobile, other, none }

/// Tells the statistics whether the player is online.
class Connection extends ValueNotifier<Net?> {
  /// Null until known.
  Connection([super.value]);

  bool? get online => value == null ? null : value != Net.none;

  static Connection create() => kIsWeb ? Connection() : _PhoneConnection();

  Future<void> watch() async {}
}

class _PhoneConnection extends Connection {
  StreamSubscription<void>? _sub;

  @override
  Future<void> watch() async {
    try {
      _sub ??= Connectivity().onConnectivityChanged.listen(_take);
      _take(await Connectivity().checkConnectivity());
    } catch (e) {
      debugPrint('Connection unknown: $e');
    }
  }

  void _take(List<ConnectivityResult> now) =>
      value = now.contains(ConnectivityResult.wifi)
      ? Net.wifi
      : now.contains(ConnectivityResult.mobile)
      ? Net.mobile
      : now.every((r) => r == ConnectivityResult.none)
      ? Net.none
      : Net.other;
}
