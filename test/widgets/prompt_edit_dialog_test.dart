import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/prompt_edit_dialog.dart';
import 'package:make_it_sound_natural/widgets/prompt_field.dart';

import 'dialog_harness.dart';

const _default = 'Make the text sound natural.\nKeep its meaning.';

const _rule = 'keep the tone of the writer and add no facts of your own.';

/// About as long as the prompts that people write for themselves.
final String _long = [
  for (var i = 1; i <= 80; i++) 'Rule $i: $_rule',
].join('\n');

void main() {
  late List<String?> results;

  setUp(() => results = []);

  Future<void> open(
    WidgetTester tester, {
    String current = '',
    String byDefault = _default,
    Size window = const Size(1180, 720),
    double menuFontSize = 14,
    Locale locale = const Locale('en'),
    bool reducesMotion = false,
  }) async {
    await pumpDialogPage(
      tester,
      window: window,
      menuFontSize: menuFontSize,
      locale: locale,
      reducesMotion: reducesMotion,
      onOpen: (context) async => results.add(
        await showAppDialog<String>(
          context: context,
          builder: (context) => PromptEditDialog(
            currentPrompt: current,
            defaultPrompt: byDefault,
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  EditableTextState editor(WidgetTester tester) =>
      tester.state(find.byType(EditableText));

  TextEditingController text(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!;

  FocusNode focus(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).focusNode!;

  /// The cursor, seen from the top left corner of the box.
  Rect cursor(WidgetTester tester) {
    final lines = editor(tester).renderEditable;
    return lines
        .getLocalRectForCaret(text(tester).selection.extent)
        .shift(
          lines.localToGlobal(Offset.zero) -
              tester.getTopLeft(find.byType(PromptField)),
        );
  }

  /// Writes [letters] at the cursor, as the keyboard does.
  Future<void> write(WidgetTester tester, String letters) async {
    final before = text(tester).value;
    tester.testTextInput.updateEditingValue(
      before.replaced(before.selection, letters),
    );
    await tester.pumpAndSettle();
  }

  bool canSave(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
          .onPressed !=
      null;

  final reset = find.widgetWithText(TextButton, 'Reset to Default');
  final isOpen = find.byType(PromptEditDialog);
  const beside = Offset(20, 20);
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  group('Save', () {
    testWidgets('waits for a change and gives the text back without the space '
        'around it', (tester) async {
      await open(tester, current: 'Keep it short.');
      expect(canSave(tester), isFalse);

      await write(tester, '!');
      expect(canSave(tester), isTrue);
      await tester.enterText(find.byType(TextField), 'Keep it short.');
      await tester.pump();
      expect(canSave(tester), isFalse);

      await tester.enterText(find.byType(TextField), '\n Be brief. \n');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(isOpen, findsNothing);
      expect(results, ['Be brief.']);
    });

    for (final (what, words) in [
      ('no text', ''),
      ('a blank text', ' \n '),
      ('the default text', '$_default\n'),
    ]) {
      testWidgets('takes $what for the default one', (tester) async {
        await open(tester, current: 'Keep it short.');

        await tester.enterText(find.byType(TextField), words);
        await tester.pump();
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(results, ['']);
      });
    }
  });

  for (final button in ['Save', 'Cancel']) {
    testWidgets('a double click on $button closes nothing else', (
      tester,
    ) async {
      await open(tester);
      await write(tester, '!');
      final place = tester.getCenter(find.text(button));

      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tapAt(place);
      await tester.pumpAndSettle();

      expect(isOpen, findsNothing);
      expect(find.text('open'), findsOneWidget);
      expect(results, hasLength(1));
    });
  }

  group('Reset to Default', () {
    testWidgets('is there only while the text is another one', (tester) async {
      await open(tester);
      expect(find.text('Using default'), findsOneWidget);
      expect(reset, findsNothing);

      await write(tester, ' And be brief.');
      expect(find.text('Using default'), findsNothing);
      expect(reset, findsOneWidget);

      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(text(tester).text, _default);
      expect(find.text('Using default'), findsOneWidget);
      expect(reset, findsNothing);
      expect(canSave(tester), isFalse);
    });

    testWidgets('can be saved over an own text', (tester) async {
      await open(tester, current: 'Keep it short.');

      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(canSave(tester), isTrue);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(results, ['']);
    });

    testWidgets('hands the keyboard over to the text', (tester) async {
      await open(tester, current: 'Keep it short.');
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(focus(tester).hasFocus, isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();

      expect(text(tester).text, _default);
      expect(focus(tester).hasFocus, isTrue);
      await write(tester, '!');
      expect(text(tester).text, '$_default!');
    }, variant: macOS);
  });

  group('closes', () {
    testWidgets('with a click beside it while nothing is changed', (
      tester,
    ) async {
      await open(tester, current: 'Keep it short.');
      await tester.pump(const Duration(seconds: 1));

      await write(tester, '!');
      await tester.tapAt(beside);
      await tester.pumpAndSettle();
      expect(isOpen, findsOneWidget);
      expect(text(tester).text, 'Keep it short.!');

      await tester.enterText(find.byType(TextField), 'Keep it short.');
      await tester.tapAt(beside);
      await tester.pumpAndSettle();
      expect(isOpen, findsNothing);
      expect(results, [null]);
    });

    testWidgets('not with the second click of the one that opened it', (
      tester,
    ) async {
      await open(tester);

      await tester.tapAt(beside);
      await tester.pumpAndSettle();
      expect(isOpen, findsOneWidget);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.tapAt(beside);
      await tester.pumpAndSettle();
      expect(isOpen, findsNothing);
    });

    testWidgets('not with a click on its title', (tester) async {
      await open(tester);
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(
        find.text('Edit AI Prompt'),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();

      expect(isOpen, findsOneWidget);
    }, variant: macOS);

    testWidgets('with Escape although the text is changed', (tester) async {
      await open(tester);
      await write(tester, '!');

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(isOpen, findsNothing);
      expect(results, [null]);
    });

    testWidgets('with Cancel', (tester) async {
      await open(tester);
      await write(tester, '!');

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(isOpen, findsNothing);
      expect(results, [null]);
    });
  });

  group('a long text', () {
    testWidgets('shows its beginning, with the cursor behind the end', (
      tester,
    ) async {
      await open(tester, current: _long);

      expect(focus(tester).hasFocus, isTrue);
      expect(
        text(tester).selection,
        TextSelection.collapsed(offset: _long.length),
      );
      expect(editor(tester).renderEditable.offset.pixels, 0);
    }, variant: macOS);

    testWidgets('always shows the line that is typed', (tester) async {
      await open(tester, current: _long);
      final height = tester.getSize(find.byType(PromptField)).height;

      Future<void> expectVisible(String letters) async {
        await write(tester, letters);
        expect(cursor(tester).top, greaterThanOrEqualTo(8));
        expect(cursor(tester).bottom, lessThanOrEqualTo(height - 8));
      }

      await expectVisible('!');
      await expectVisible('\n');
      await expectVisible('And the last rule.');
      text(tester).selection = const TextSelection.collapsed(offset: 0);
      await expectVisible('First: ');
      text(tester).selection = TextSelection.collapsed(
        offset: _long.length ~/ 2,
      );
      await expectVisible('\n');
      await expectVisible('word ' * 60);
    }, variant: macOS);

    testWidgets('builds nothing around it anew with every key', (tester) async {
      await open(tester, current: _long);
      await write(tester, '!');
      final around = tester.widget(find.byType(AppDialogShell));

      for (final letter in 'quick'.characters) {
        await write(tester, letter);
      }
      text(tester).selection = const TextSelection.collapsed(offset: 5);
      await tester.pump();

      expect(tester.widget(find.byType(AppDialogShell)), same(around));
    });
  });

  testWidgets('a text runs in its own direction', (tester) async {
    TextDirection direction() => editor(tester).renderEditable.textDirection;
    await open(tester, current: 'اجعل الجمل قصيرة.');
    expect(direction(), TextDirection.rtl);

    await tester.enterText(find.byType(TextField), 'Keep it short.');
    await tester.pump();
    expect(direction(), TextDirection.ltr);

    // The hint runs as the words of the app.
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(direction(), TextDirection.ltr);
    expect(find.text('Enter your custom prompt...'), findsOneWidget);
  });

  testWidgets('screen readers know the text by its name', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, current: 'Keep it short.');

    expect(
      tester.getSemantics(find.byType(EditableText)),
      containsSemantics(
        label: 'Custom Prompt',
        value: 'Keep it short.',
        isTextField: true,
        isMultiline: true,
        isFocused: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('can be used at once when macOS wants less movement', (
    tester,
  ) async {
    await open(tester, reducesMotion: true);

    expect(tester.binding.hasScheduledFrame, isFalse);
    await write(tester, '!');
    expect(canSave(tester), isTrue);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (window, menuFontSize) in [
      (const Size(980, 600), 20.0),
      (const Size(800, 600), 14.0),
    ]) {
      testWidgets('fits into $window in $locale', (tester) async {
        await open(
          tester,
          current: _long,
          window: window,
          locale: locale,
          menuFontSize: menuFontSize,
        );

        expect(tester.takeException(), isNull);
        final box = tester.getRect(find.byType(PromptField));
        final buttons = tester.getRect(find.byType(FilledButton));
        expect(box.height, greaterThan(150));
        expect(buttons.top, greaterThan(box.bottom));
        expect(buttons.bottom, lessThan(window.height));
      });
    }
  }
}
