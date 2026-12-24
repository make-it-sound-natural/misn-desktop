import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/saving_dialog.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';

import 'provider_test_support.dart';

void main() {
  final dialog = find.byType(AppDialogShell);
  late List<DialogField> fields;

  /// What the dialog has tried to save.
  late List<String> tries;

  setUp(() {
    fields = [DialogField(), DialogField('old')];
    tries = [];
  });

  tearDown(() {
    for (final field in fields) {
      field.dispose();
    }
  });

  /// Opens a dialog that saves its first field, as [answer] says.
  Future<List<String?>> open(
    WidgetTester tester, {
    FutureOr<String?> Function(String text)? answer,
    bool canSave = true,
  }) => openDialog(
    tester,
    (context) => showAppDialog<String>(
      context: context,
      builder: (_) => SavingDialog(
        title: 'New name',
        saveLabel: 'Save',
        canSave: canSave,
        fields: fields,
        onSave: () async {
          final text = fields.first.value;
          tries.add(text);
          return answer == null ? text : await answer(text);
        },
        contentBuilder: (submit) => [
          for (final (index, field) in fields.indexed)
            AppFieldBox(
              key: ValueKey(index),
              label: 'Field $index',
              controller: field.text,
              focusNode: field.focus,
              error: field.problem,
              onSubmitted: (_) => submit(),
            ),
        ],
      ),
    ),
  );

  Future<void> type(WidgetTester tester, String text) =>
      tester.enterText(find.byKey(const ValueKey(0)), text);

  testWidgets('closes with what it has saved', (tester) async {
    final results = await open(tester);
    await type(tester, '  Ann ');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(results, ['Ann']);
  });

  testWidgets('saves when the user presses Enter', (tester) async {
    final results = await open(tester);
    await type(tester, 'Ann');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(results, ['Ann']);
  });

  for (final (name, close) in <(String, Future<void> Function(WidgetTester))>[
    ('Cancel', (tester) => tester.tap(find.text('Cancel'))),
    ('Escape', (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
  ]) {
    testWidgets('$name closes it, but not while it saves', (tester) async {
      final answer = Completer<String?>();
      final results = await open(tester, answer: (_) => answer.future);
      await type(tester, 'Ann');
      await tester.tap(find.text('Save'));
      await tester.pump();

      await close(tester);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      expect(results, isEmpty);

      answer.complete(null);
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);

      await close(tester);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(results, [null]);
    });
  }

  testWidgets('a press beside it closes it, but not while it saves', (
    tester,
  ) async {
    const beside = Offset(20, 300);
    final answer = Completer<String?>();
    final results = await open(tester, answer: (_) => answer.future);
    await tester.tap(find.text('Save'));
    await tester.pump();

    await tester.tapAt(beside);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);

    answer.complete(null);
    await tester.pumpAndSettle();
    await tester.tapAt(beside);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(results, [null]);
  });

  testWidgets('a press beside it loses nothing that was typed', (tester) async {
    const beside = Offset(20, 300);
    final last = find.byKey(const ValueKey(1));
    final results = await open(tester);
    await tester.enterText(last, 'new');
    await tester.pump();

    await tester.tapAt(beside);
    await tester.pumpAndSettle();
    expect(dialog, findsOneWidget);
    expect(find.text('new'), findsOneWidget);

    await tester.enterText(last, 'old');
    await tester.pump();
    await tester.tapAt(beside);
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(results, [null]);
  });

  testWidgets('saves only once, however often one asks', (tester) async {
    final answer = Completer<String?>();
    final results = await open(tester, answer: (_) => answer.future);
    await type(tester, 'Ann');

    await tester.tap(find.text('Save'));
    await tester.tap(find.text('Save'));
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(find.text('Save'));
    answer.complete('Ann');
    await tester.pump(const Duration(milliseconds: 20));
    // It has begun to fade out.
    await tester.tap(find.text('Save'), warnIfMissed: false);
    await tester.pumpAndSettle();

    expect(tries, ['Ann']);
    expect(results, ['Ann']);
  });

  testWidgets('leaves the page alone that somebody else has gone back to', (
    tester,
  ) async {
    final answer = Completer<String?>();
    await open(tester, answer: (_) => answer.future);
    await tester.tap(find.text('Save'));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump(const Duration(milliseconds: 20));
    expect(dialog, findsOneWidget, reason: 'it is still fading out');

    answer.complete('Ann');
    await tester.pumpAndSettle();

    expect(dialog, findsNothing);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('leads to the first problem and can save again', (tester) async {
    final results = await open(
      tester,
      answer: (text) {
        if (text == 'Ann') return text;
        fields.last.problem = 'Too old';
        return null;
      },
    );
    await type(tester, 'Bob');

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Too old'), findsOneWidget);
    expect(fields.last.focus.hasPrimaryFocus, isTrue);
    expect(results, isEmpty);

    await type(tester, 'Ann');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tries, ['Bob', 'Ann']);
    expect(results, ['Ann']);
  });

  testWidgets('can be used after an error that nobody has expected', (
    tester,
  ) async {
    var isBroken = true;
    final results = await open(
      tester,
      answer: (text) => isBroken ? throw StateError('broken') : text,
    );
    await type(tester, 'Ann');

    final errors = <Object>[];
    await runZonedGuarded(
      () => tester.tap(find.text('Save')),
      (error, _) => errors.add(error),
    );
    await tester.pumpAndSettle();
    expect(errors, [isA<StateError>()]);
    expect(dialog, findsOneWidget);

    isBroken = false;
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(results, ['Ann']);
  });

  testWidgets('saves nothing as long as something is missing', (tester) async {
    await open(tester, canSave: false);

    await tester.tap(find.text('Save'));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(tries, isEmpty);
    expect(dialog, findsOneWidget);
  });
}
