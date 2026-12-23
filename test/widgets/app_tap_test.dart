import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';

import 'control_harness.dart';

void main() {
  Widget control({
    required FocusNode focusNode,
    required VoidCallback? onTap,
  }) => AppTap(
    focusNode: focusNode,
    onTap: onTap,
    builder: (context, state) => const SizedBox(width: 80, height: 40),
  );

  testWidgets('a control that is off for a moment keeps the focus', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    var taps = 0;
    await pumpControl(
      tester,
      control(focusNode: node, onTap: () => taps++),
    );
    node.requestFocus();
    await tester.pump();

    await pumpControl(tester, control(focusNode: node, onTap: null));
    await tester.pump();
    expect(node.hasFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    expect(taps, 0);

    await pumpControl(
      tester,
      control(focusNode: node, onTap: () => taps++),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    expect(taps, 1);
  });

  testWidgets('a control that is off does not take the focus', (tester) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await pumpControl(tester, control(focusNode: node, onTap: null));

    node.requestFocus();
    await tester.pump();

    expect(node.hasFocus, isFalse);
  });

  testWidgets('a control that is off cannot be reached again once left', (
    tester,
  ) async {
    final node = FocusNode();
    addTearDown(node.dispose);
    await pumpControl(tester, control(focusNode: node, onTap: () {}));
    node.requestFocus();
    await tester.pump();
    await pumpControl(tester, control(focusNode: node, onTap: null));
    await tester.pump();

    node.unfocus();
    await tester.pump();
    await tester.pump();
    node.requestFocus();
    await tester.pump();

    expect(node.hasFocus, isFalse);
  });
}
