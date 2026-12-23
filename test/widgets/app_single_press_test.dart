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

  testWidgets('a held key stays out of a field that its press has opened', (
    tester,
  ) async {
    final field = FocusNode();
    addTearDown(field.dispose);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, app) => AppSinglePress(child: app!),
        home: Material(
          child: Column(
            children: [
              TextButton(
                autofocus: true,
                onPressed: field.requestFocus,
                child: const Text('go'),
              ),
              TextField(focusNode: field),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(field.hasPrimaryFocus, isTrue);
    expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter), isTrue);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
    expect(await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter), isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
  });
}
