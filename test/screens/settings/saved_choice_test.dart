import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/settings/saved_choice.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

void main() {
  tearDown(dismissAppToast);

  testWidgets('knows nothing before the value is read', (tester) async {
    final page = _Page(tester);
    await page.pump();
    expect(page.shown, 'null');
    expect(page.canChoose, isFalse);

    page.reading.complete('red');
    await tester.pump();
    expect(page.shown, 'red');
    expect(page.canChoose, isTrue);

    await page.pump();
    expect(page.calls, ['read']);
  });

  group('that takes an early choice', () {
    testWidgets('keeps it when the saved value comes later', (tester) async {
      final page = _Page(tester, takesEarlyChoice: true);
      await page.pump();
      await tester.tap(find.text('Blue'));
      page.saving.complete();
      await tester.pump();
      expect(page.shown, 'blue');

      page.reading.complete('red');
      await tester.pump();
      expect(page.shown, 'blue');
    });

    testWidgets('shows the saved value when it fails', (tester) async {
      final page = _Page(tester, takesEarlyChoice: true);
      await page.pump();
      await tester.tap(find.text('Blue'));
      page.reading.complete('red');
      await tester.pump();
      expect(page.shown, 'red');
      expect(page.canChoose, isFalse);

      page.saving.completeError(Exception('full'));
      await tester.pumpAndSettle();
      expect(page.shown, 'red');
      expect(page.canChoose, isTrue);
    });
  });

  testWidgets('shows the old value until the other one is saved', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.chooseBlue();
    expect(page.calls, ['read', 'save blue']);
    expect(page.shown, 'red');
    expect(page.canChoose, isFalse);

    page.saving.complete();
    await tester.pump();
    expect(page.shown, 'blue');
    expect(page.canChoose, isTrue);
    expect(find.byType(AppToast), findsNothing);
  });

  testWidgets('keeps the old value when the other one cannot be saved', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.chooseBlue();
    page.saving.completeError(Exception('full'));
    await tester.pumpAndSettle();

    expect(page.shown, 'red');
    expect(page.canChoose, isTrue);
    final message = tester.widget<AppToast>(find.byType(AppToast));
    expect(message.message, 'Could not save the colour');
    expect(message.kind, AppToastKind.error);
  });

  testWidgets('takes the message back when the next try is saved', (
    tester,
  ) async {
    final page = _Page(tester);
    await page.chooseBlue();
    page.saving.completeError(Exception('full'));
    await tester.pumpAndSettle();
    expect(find.byType(AppToast), findsOneWidget);

    page.saving = Completer()..complete();
    await tester.tap(find.text('Blue'));
    await tester.pumpAndSettle();

    expect(page.shown, 'blue');
    expect(find.byType(AppToast), findsNothing);
  });

  testWidgets('leaves a message that is about something else', (tester) async {
    final page = _Page(tester);
    await page.chooseBlue();
    showAppToast(tester.element(find.text('Blue')), 'Copied');

    page.saving.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Copied'), findsOneWidget);
  });

  testWidgets('is quiet when the page has gone meanwhile', (tester) async {
    final page = _Page(tester);
    await page.chooseBlue();
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    page.saving.completeError(Exception('full'));
    await tester.pumpAndSettle();

    expect(find.byType(AppToast), findsNothing);
  });
}

/// A page with one setting. The test says when its value is read and saved.
class _Page {
  _Page(this.tester, {this.takesEarlyChoice = false});

  final WidgetTester tester;
  final bool takesEarlyChoice;
  final reading = Completer<String>();
  Completer<void> saving = Completer();
  final List<String> calls = [];

  String get shown => tester.widget<Text>(find.byKey(const Key('saved'))).data!;

  bool get canChoose =>
      tester.widget<TextButton>(find.byType(TextButton)).enabled;

  Future<void> pump() => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SavedChoice<String>(
          name: 'colour',
          read: () {
            calls.add('read');
            return reading.future;
          },
          save: (value) {
            calls.add('save $value');
            return saving.future;
          },
          failure: 'Could not save the colour',
          takesEarlyChoice: takesEarlyChoice,
          builder: (context, saved, onChosen) => Column(
            children: [
              Text('$saved', key: const Key('saved')),
              TextButton(
                onPressed: onChosen == null ? null : () => onChosen('blue'),
                child: const Text('Blue'),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  /// Opens the page with red and chooses blue.
  Future<void> chooseBlue() async {
    reading.complete('red');
    await pump();
    await tester.pump();
    await tester.tap(find.text('Blue'));
    await tester.pump();
  }
}
