import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';

void main() {
  testWidgets('a held key presses a button once', (tester) async {
    var presses = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, app) => AppSinglePress(child: app!),
        home: TextButton(
          autofocus: true,
          onPressed: () => presses++,
          child: const Text('go'),
        ),
      ),
    );
    await tester.pump();

    for (final key in [
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.space,
    ]) {
      presses = 0;
      await tester.sendKeyDownEvent(key);
      expect(
        await tester.sendKeyRepeatEvent(key),
        isTrue,
        reason: 'macOS beeps at a key that nobody wants',
      );
      await tester.sendKeyUpEvent(key);
      expect(presses, 1, reason: key.debugName);
    }
  });

  testWidgets('a held key goes on in a text field', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, app) => AppSinglePress(child: app!),
        home: const Material(child: TextField(autofocus: true)),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
    expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space), isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
  });
}
