import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_field.dart';

import 'home_test_support.dart';

void main() {
  Future<TextEditingController> pumpField(
    WidgetTester tester, {
    String text = '',
    Size size = const Size(420, 300),
    TextDirection? textDirection,
  }) async {
    final controller = TextEditingController(text: text);
    addTearDown(controller.dispose);
    await pumpInApp(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox.fromSize(
            size: size,
            child: RewriteField(
              label: 'Context (optional)',
              labelWithText: 'Context',
              placeholder: 'Details',
              controller: controller,
              onClear: controller.clear,
              note: const Text('Note'),
            ),
          ),
        ),
      ),
      textDirection: textDirection,
    );
    return controller;
  }

  TextField fieldOf(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField));

  testWidgets('can be emptied only when there is a text', (tester) async {
    final controller = await pumpField(tester);
    expect(find.text('Clear'), findsNothing);
    expect(find.text('Context (optional)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'For a client');
    await tester.pump();
    expect(find.text('Context'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(find.text('Clear'), findsNothing);
    expect(fieldOf(tester).focusNode!.hasFocus, isTrue);
  });

  testWidgets('its name gives it the focus', (tester) async {
    await pumpField(tester);
    await tester.tap(find.text('Context (optional)'));
    await tester.pump();

    expect(fieldOf(tester).focusNode!.hasFocus, isTrue);
  });

  testWidgets('drops the note when it is low', (tester) async {
    await pumpField(tester);
    expect(find.text('Note'), findsOneWidget);

    await pumpField(tester, size: const Size(420, 170));
    expect(find.text('Note'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a text runs in its own direction', (tester) async {
    await pumpField(tester, text: 'مرحبا بكم');
    expect(fieldOf(tester).textDirection, TextDirection.rtl);

    await pumpField(
      tester,
      text: 'Hello',
      textDirection: TextDirection.rtl,
    );
    expect(fieldOf(tester).textDirection, TextDirection.ltr);

    // The placeholder is a sentence of the app.
    await pumpField(tester, textDirection: TextDirection.rtl);
    expect(fieldOf(tester).textDirection, isNull);
  });
}
