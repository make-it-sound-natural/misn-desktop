import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_tip.dart';

import 'control_harness.dart';

const _message = 'Puts it there';

void main() {
  /// Lets the pointer rest on the button until its message is there.
  Future<TestGesture> rest(WidgetTester tester) async {
    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(find.text('Apply')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    return mouse;
  }

  /// Lets time pass picture by picture. Nothing may go wrong meanwhile.
  Future<void> waitQuietly(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(tester.takeException(), isNull);
    }
    await tester.pumpAndSettle();
  }

  testWidgets('explains a control under the resting pointer', (tester) async {
    await pumpControl(tester, const _Once());
    await rest(tester);
    expect(find.text(_message), findsOneWidget);
  });

  testWidgets('says nothing without a message', (tester) async {
    await pumpControl(tester, const _Once(message: null));
    await rest(tester);
    expect(find.byType(Text), findsOneWidget);
  });

  testWidgets('goes when a click takes its message away', (tester) async {
    await pumpControl(tester, const _Once());
    final mouse = await rest(tester);

    await mouse.down(tester.getCenter(find.text('Apply')));
    await tester.pump(const Duration(milliseconds: 40));
    await mouse.up();
    await waitQuietly(tester);

    expect(find.text(_message), findsNothing);
  });

  testWidgets('goes when its message is taken away as it appears', (
    tester,
  ) async {
    await pumpControl(tester, const _Once());
    final button = find.byType(TextButton);
    final mouse = await addMouse(tester);
    await mouse.moveTo(tester.getCenter(button));
    // The click comes between the message and its first picture.
    final wait = TooltipTheme.of(tester.element(button)).waitDuration!;
    Timer(wait, tester.widget<TextButton>(button).onPressed!);
    await tester.pump(wait);
    expect(tester.takeException(), isNull);
    await waitQuietly(tester);

    expect(find.text(_message), findsNothing);
  });

  testWidgets('goes when a key takes its message away', (tester) async {
    await pumpControl(tester, const _Once());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await rest(tester);
    final focus = FocusManager.instance.primaryFocus;

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await waitQuietly(tester);

    expect(find.text(_message), findsNothing);
    expect(FocusManager.instance.primaryFocus, focus);
  });
}

/// A button that needs no explanation any more once it was pressed.
class _Once extends StatefulWidget {
  const _Once({this.message = _message});

  final String? message;

  @override
  State<_Once> createState() => _OnceState();
}

class _OnceState extends State<_Once> {
  late String? _message = widget.message;

  @override
  Widget build(BuildContext context) => AppTip(
    message: _message,
    child: TextButton(
      onPressed: () => setState(() => _message = null),
      child: const Text('Apply'),
    ),
  );
}
