import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Under 13, 13 to 17, or grown up.
enum AgeGroup { child, teen, adult }

/// Small things the game asks the phone itself. Phone.kt answers on Android;
/// where nobody does, the game carries on without.
class Phone {
  static const _channel = MethodChannel('blox/phone');

  static Future<T?> _ask<T>(String what, [Map<String, Object>? facts]) async {
    try {
      return await _channel.invokeMethod<T>(what, facts);
    } on MissingPluginException {
      return null;
    } catch (e) {
      debugPrint('Phone, $what: $e');
      return null;
    }
  }

  /// Another app is playing music right now, or the player is on the phone.
  static Future<bool> othersPlay() async =>
      await _ask<bool>('othersPlay') ?? false;

  static Object? _edges;

  /// Keeps Android's "back" swipe off the sides of the screen from [top] to
  /// [bottom] (real pixels) until [owner] frees them. Android allows this for a
  /// strip as high as the tray, not for the whole screen.
  static void keepEdges(Object owner, double top, double bottom) {
    _edges = owner;
    unawaited(_ask('keepEdges', {'top': top.floor(), 'bottom': bottom.ceil()}));
  }

  static void freeEdges(Object owner) {
    if (_edges != owner) return; // the next screen has them already
    _edges = null;
    unawaited(_ask('keepEdges', {'top': 0, 'bottom': 0}));
  }

  /// The age group the app store gives, in places where the law makes every app
  /// ask for it (docs/LEGAL.md). Null everywhere else: there nobody is asked.
  ///
  /// It may only be used to protect young players, never for statistics or to
  /// choose ads by age. [last] counts if the store can't say this time.
  static Future<AgeGroup?> ageGroup(AgeGroup? last) async {
    Future<T?> ask<T>(
      String what, [
      Duration patience = const Duration(seconds: 5),
    ]) => _channel.invokeMethod<T>(what).timeout(patience);
    AgeGroup? unknown;
    try {
      if (await ask<bool>('ageLaw') != true) return null;
      // An age is due here. As long as there is none, the player gets the same
      // care as a teenager.
      unknown = AgeGroup.teen;
      // The store may have to ask the player first, so there is time for that.
      if (await ask<bool>('ageShared', const Duration(minutes: 2)) != true) {
        return unknown;
      }
      return switch (await ask<int>('ageLower')) {
        null => unknown,
        < 13 => AgeGroup.child,
        < 18 => AgeGroup.teen,
        _ => AgeGroup.adult,
      };
    } catch (_) {
      return last ?? unknown;
    }
  }
}
