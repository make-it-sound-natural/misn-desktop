import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/keeps_focus_while_off.dart';

import 'control_harness.dart';

void main() {
  testWidgets('a button keeps the focus that it has, but gets none while it is '
      'off', (tester) async {
    final isOn = ValueNotifier(true);
    addTearDown(isOn.dispose);
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var presses = 0;
    await pumpControl(
      tester,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(onPressed: () {}, child: const Text('before')),
          ValueListenableBuilder(
            valueListenable: isOn,
            builder: (context, isOn, _) => KeepsFocusWhileOff(
              child: FilledButton(
                focusNode: focus,
                onPressed: isOn ? () => presses++ : null,
                child: const Text('Check'),
              ),
            ),
          ),
          TextButton(onPressed: () {}, child: const Text('after')),
        ],
      ),
    );
    Future<void> type(LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }

    await type(LogicalKeyboardKey.tab);
    await type(LogicalKeyboardKey.tab);
    expect(focus.hasPrimaryFocus, isTrue);

    isOn.value = false;
    await tester.pump();
    expect(focus.hasPrimaryFocus, isTrue);
    await type(LogicalKeyboardKey.enter);
    expect(presses, 0);

    isOn.value = true;
    await tester.pump();
    await type(LogicalKeyboardKey.enter);
    expect(presses, 1);

    isOn.value = false;
    await tester.pump();
    await type(LogicalKeyboardKey.tab);
    expect(focus.hasPrimaryFocus, isFalse);
    for (var i = 0; i < 4; i++) {
      await type(LogicalKeyboardKey.tab);
      expect(focus.hasPrimaryFocus, isFalse);
    }
  });
}
