import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Presses [key] on the Mac and waits until everything has come to rest.
Future<void> pressAndSettle(WidgetTester tester, LogicalKeyboardKey key) async {
  // Without the platform the test looks for the keys of an Android phone.
  await tester.sendKeyEvent(key, platform: 'macos');
  await tester.pumpAndSettle();
}
