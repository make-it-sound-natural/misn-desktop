import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';

void main() {
  setUp(InputModality.ensureListening);

  Future<void> click(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.expand());
    await tester.tapAt(const Offset(10, 10));
  }

  testWidgets('a key counts until the next click', (tester) async {
    await click(tester);
    expect(InputModality.isKeyboard, isFalse);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
    expect(InputModality.isKeyboard, isTrue);

    await click(tester);
    expect(InputModality.isKeyboard, isFalse);
  });

  testWidgets('shortcuts do not count, nor their keys alone', (tester) async {
    await click(tester);
    for (final modifier in [
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.controlLeft,
    ]) {
      await tester.sendKeyDownEvent(modifier, platform: 'macos');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC, platform: 'macos');
      await tester.sendKeyUpEvent(modifier, platform: 'macos');

      expect(InputModality.isKeyboard, isFalse, reason: modifier.debugName);
    }

    await tester.sendKeyEvent(LogicalKeyboardKey.keyC, platform: 'macos');
    expect(InputModality.isKeyboard, isTrue);
  });
}
