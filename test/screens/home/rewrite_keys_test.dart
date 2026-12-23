import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_keys.dart';

import 'home_test_support.dart';

void main() {
  late TestRewrite test;

  /// A screen with a text field and a button.
  Future<void> pumpKeys(
    WidgetTester tester, {
    TextDirection? textDirection,
  }) async {
    test = await TestRewrite.create();
    await pumpInApp(
      tester,
      Scaffold(
        body: RewriteKeys(
          rewrite: test.controller,
          child: Column(
            children: [
              TextField(
                controller: test.source,
                onChanged: (_) => test.controller.noteTyping(),
              ),
              ElevatedButton(onPressed: () {}, child: const Text('Button')),
            ],
          ),
        ),
      ),
      textDirection: textDirection,
    );
  }

  Future<void> pressOption(WidgetTester tester, int digit) => pressWith(
    tester,
    LogicalKeyboardKey.altLeft,
    // What the key types depends on the keyboard layout.
    LogicalKeyboardKey.exclamation,
    physicalKey: [
      PhysicalKeyboardKey.digit1,
      PhysicalKeyboardKey.digit2,
      PhysicalKeyboardKey.digit3,
      PhysicalKeyboardKey.digit4,
    ][digit - 1],
  );

  testWidgets('⌘↵ starts a run, wherever the focus is', (tester) async {
    await pumpKeys(tester);
    final answer = Completer<String>();
    test.native.generate = (_) => answer.future;
    test.source.text = 'one';

    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.enter,
    );
    expect(test.controller.state.isProcessing, isTrue);

    test.controller.cancel();
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.enter,
    );
    expect(test.controller.state.isProcessing, isTrue);

    answer.complete(markedVariants('one'));
    await tester.pump();
  });

  testWidgets('⌘↵ during a run stops it', (tester) async {
    await pumpKeys(tester);
    final answer = Completer<String>();
    test.native.generate = (_) => answer.future;
    unawaited(test.run('one'));
    await tester.pump();

    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.enter,
    );
    expect(test.controller.state.isProcessing, isFalse);

    answer.complete(markedVariants('one'));
    await tester.pump();
  });

  testWidgets('Escape stops a run, then closes the corrections', (
    tester,
  ) async {
    await pumpKeys(tester);
    await test.run('one');
    test.controller.openCorrections(1);
    final answer = Completer<String>();
    test.native.generate = (_) => answer.future;
    unawaited(test.run('two'));
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(test.controller.state.isProcessing, isFalse);
    expect(test.controller.state.openedIndex, 1);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    expect(test.controller.state.openedIndex, isNull);

    answer.complete(markedVariants('two'));
    await tester.pump();
  });

  testWidgets('⌥1 to ⌥4 highlight a style by the place of the key', (
    tester,
  ) async {
    await pumpKeys(tester);
    await pressOption(tester, 2);
    expect(test.controller.state.selectedIndex, isNull);

    await test.run('one');
    for (final digit in [4, 1, 3, 2]) {
      await pressOption(tester, digit);
      expect(test.controller.state.selectedIndex, digit - 1);
      expect(test.controller.state.appliedIndex, isNull);
    }
  });

  testWidgets('⌥↵ applies the highlighted style', (tester) async {
    final copied = collectClipboard();
    await pumpKeys(tester);
    await test.run('one');
    test.controller.choose(3);

    await pressWith(
      tester,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.enter,
    );
    await tester.pump(const Duration(seconds: 1));

    expect(copied, ['one concise']);
    expect(test.controller.state.appliedIndex, 3);
  });

  testWidgets('⌥ keys belong to somebody who writes on in a field', (
    tester,
  ) async {
    await pumpKeys(tester);
    await test.run('one');
    final selected = test.controller.state.selectedIndex;
    await tester.enterText(find.byType(TextField), 'one and more');
    await tester.pump();

    await pressOption(tester, 4);
    expect(test.controller.state.selectedIndex, selected);

    // Out of the field they work again.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await pressOption(tester, 4);
    expect(test.controller.state.selectedIndex, 3);
  });

  testWidgets('⌥ keys work in a field that is only read', (tester) async {
    await pumpKeys(tester);
    await tester.enterText(find.byType(TextField), 'one');
    await test.run('one');
    await tester.pump();

    await pressOption(tester, 4);
    expect(test.controller.state.selectedIndex, 3);
  });

  testWidgets('← and → go round the styles', (tester) async {
    await pumpKeys(tester);
    await test.run('one');
    test.controller.choose(0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(test.controller.state.selectedIndex, 3);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(test.controller.state.selectedIndex, 1);
  });

  testWidgets('← and → follow the direction of the page', (tester) async {
    await pumpKeys(tester, textDirection: TextDirection.rtl);
    await test.run('one');
    test.controller.choose(0);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(test.controller.state.selectedIndex, 1);
  });

  testWidgets('arrows in a text field move its cursor', (tester) async {
    await pumpKeys(tester);
    await test.run('one');
    test.controller.choose(0);
    await tester.showKeyboard(find.byType(TextField));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    expect(test.controller.state.selectedIndex, 0);
  });
}
