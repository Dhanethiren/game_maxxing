import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs around every test file. There is no phone behind the tests, so nobody
/// would ever answer the game's questions to it (lib/services/phone.dart).
/// Tests that care answer themselves: phone_test.dart.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('blox/phone'),
          (_) async => null,
        );
  });
  await testMain();
}
