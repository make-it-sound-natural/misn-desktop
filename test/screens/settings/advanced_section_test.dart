import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_switch.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/prompt_edit_dialog.dart';

import '../../widgets/control_harness.dart';
import 'settings_page_harness.dart';

final Finder _edit = find.widgetWithText(OutlinedButton, 'Edit');
final Finder _editor = find.byType(PromptEditDialog, skipOffstage: false);
final Finder _switch = find.byKey(const Key('diagnosticLogs-switch'));
final Finder _show = find.byKey(const Key('diagnosticLogs-showInFinder'));
final Finder _delete = find.byKey(const Key('diagnosticLogs-delete'));

void main() {
  SettingsPageHarness harnessOf(
    WidgetTester tester, {
    String customPrompt = '',
  }) => SettingsPageHarness(
    tester,
    SettingsSectionId.advanced,
    saved: {'custom_prompt': customPrompt},
  );

  bool canDelete(WidgetTester tester) =>
      tester.widget<OutlinedButton>(_delete).onPressed != null;

  group('the prompt', () {
    testWidgets('is edited, saved on both sides and confirmed', (tester) async {
      final page = harnessOf(tester);
      await page.pump();
      expect(find.text('Using default'), findsOneWidget);

      await tester.tap(_edit);
      await tester.pumpAndSettle();
      expect(find.text('Default prompt.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Keep it short.');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(_editor, findsNothing);
      expect(await page.saved('custom_prompt'), 'Keep it short.');
      expect(page.native.argumentsOf('setCustomPrompt'), ['Keep it short.']);
      expect(find.text('Custom prompt is active'), findsOneWidget);
      expect(find.text('Prompt saved'), findsOneWidget);
      expect(
        tester.widget<AppToast>(find.byType(AppToast)).kind,
        AppToastKind.success,
      );
    });

    testWidgets('goes back to the one of the app', (tester) async {
      final page = harnessOf(tester, customPrompt: 'Keep it short.');
      await page.pump();
      expect(find.text('Custom prompt is active'), findsOneWidget);

      await tester.tap(_edit);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset to Default'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(await page.saved('custom_prompt'), '');
      expect(page.native.argumentsOf('setCustomPrompt'), ['']);
      expect(find.text('Using default'), findsOneWidget);
      expect(find.text('Prompt reset to default'), findsOneWidget);
    });

    testWidgets('stays as it is after Cancel', (tester) async {
      final page = harnessOf(tester, customPrompt: 'Keep it short.');
      await page.pump();

      await tester.tap(_edit);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Something else.');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(await page.saved('custom_prompt'), 'Keep it short.');
      expect(page.native.argumentsOf('setCustomPrompt'), isEmpty);
      expect(find.byType(AppToast), findsNothing);
    });

    testWidgets('has one editor after several quick clicks', (tester) async {
      await harnessOf(tester).pump();

      final button = tester.getCenter(_edit);
      await tester.tapAt(button);
      await tester.tapAt(button);
      await tester.pump(const Duration(milliseconds: 120));
      await tester.tapAt(button);
      await tester.pumpAndSettle();
      expect(_editor, findsOneWidget);

      // It can be opened again later.
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_editor, findsNothing);
      await tester.tap(_edit);
      await tester.pumpAndSettle();
      expect(_editor, findsOneWidget);
    });

    testWidgets('can be edited as soon as it is known', (tester) async {
      final page = harnessOf(tester);
      final defaultPrompt = Completer<Object?>();
      page.native.answers['getDefaultPrompt'] = () => defaultPrompt.future;
      await page.pump();
      expect(find.text('Using default'), findsNothing);
      final button = tester.getRect(_edit);

      await tester.tap(_edit);
      await tester.pumpAndSettle();
      expect(_editor, findsNothing);

      defaultPrompt.complete('Default prompt.');
      await tester.pumpAndSettle();
      expect(find.text('Using default'), findsOneWidget);
      expect(tester.getRect(_edit), button);
      await tester.tap(_edit);
      await tester.pumpAndSettle();
      expect(_editor, findsOneWidget);
    });

    testWidgets('is saved although its page is gone', (tester) async {
      final page = harnessOf(tester);
      await page.pump();
      await tester.tap(_edit);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Keep it short.');
      page.section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(await page.saved('custom_prompt'), 'Keep it short.');
      expect(page.native.argumentsOf('setCustomPrompt'), ['Keep it short.']);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'gives the keyboard back to its button',
      (tester) async {
        final page = harnessOf(tester);
        await page.pump();
        await page.tabTo(_edit);

        await page.type(LogicalKeyboardKey.enter);
        expect(page.hasFocus(find.byType(TextField)), isTrue);
        await page.type(LogicalKeyboardKey.escape);

        expect(_editor, findsNothing);
        expect(page.hasFocus(_edit), isTrue);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );
  });

  group('the logs', () {
    testWidgets('can be deleted while there are some', (tester) async {
      final page = harnessOf(tester);
      page.native.answers['hasDiagnostics'] = () => false;
      await page.pump();
      expect(canDelete(tester), isFalse);

      await tester.tap(_switch);
      await tester.pumpAndSettle();
      expect(canDelete(tester), isTrue);

      await tester.tap(_delete);
      await tester.pumpAndSettle();
      expect(find.text('Logs deleted'), findsOneWidget);
      expect(canDelete(tester), isFalse);
      expect(tester.widget<AppSwitch>(_switch).value, isTrue);
    });

    testWidgets('can be deleted again when the app comes back', (tester) async {
      final page = harnessOf(tester);
      page.native.answers['hasDiagnostics'] = () => false;
      await page.pump();
      expect(canDelete(tester), isFalse);

      page.native.answers['hasDiagnostics'] = () => true;
      await page.comeBack();

      expect(canDelete(tester), isTrue);
    });

    testWidgets('are deleted once by a double click', (tester) async {
      final page = harnessOf(tester);
      final answer = Completer<Object?>();
      page.native.answers['deleteDiagnostics'] = () => answer.future;
      await page.pump();

      await tester.tap(_delete);
      await tester.tap(_delete);
      await tester.pump();
      answer.complete(null);
      await tester.pumpAndSettle();

      expect(page.native.argumentsOf('deleteDiagnostics'), hasLength(1));
      expect(canDelete(tester), isFalse);
    });

    testWidgets('can be deleted again after a failure', (tester) async {
      final page = harnessOf(tester);
      page.native.answers['deleteDiagnostics'] = () =>
          throw PlatformException(code: 'DIAGNOSTICS_DELETE_ERROR');
      await page.pump();

      await tester.tap(_delete);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't delete the logs"), findsOneWidget);
      expect(canDelete(tester), isTrue);

      page.native.answers['deleteDiagnostics'] = () => null;
      await tester.tap(_delete);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't delete the logs"), findsNothing);
      expect(find.text('Logs deleted'), findsOneWidget);
    });

    testWidgets('are deleted with the keyboard, which stays there', (
      tester,
    ) async {
      final page = harnessOf(tester);
      await page.pump();
      await page.tabTo(_delete);

      await page.type(LogicalKeyboardKey.enter);
      await page.type(LogicalKeyboardKey.enter);
      expect(page.native.argumentsOf('deleteDiagnostics'), hasLength(1));
      expect(page.native.argumentsOf('showDiagnosticsFolder'), isEmpty);
      expect(canDelete(tester), isFalse);
      expect(page.hasFocus(_delete), isTrue);

      await page.type(
        LogicalKeyboardKey.tab,
        holding: LogicalKeyboardKey.shiftLeft,
      );
      expect(page.hasFocus(_show), isTrue);
    });

    testWidgets('keep the switch when macOS refuses the folder', (
      tester,
    ) async {
      final page = harnessOf(tester);
      page.native.answers['setDiagnosticsEnabled'] = () =>
          throw PlatformException(code: 'DIAGNOSTICS_FOLDER_ERROR');
      await page.pump();
      await page.tabTo(_switch);

      await page.type(LogicalKeyboardKey.space);

      expect(find.text("Couldn't create the logs folder"), findsOneWidget);
      expect(tester.widget<AppSwitch>(_switch).value, isFalse);
      expect(tester.widget<AppSwitch>(_switch).onChanged, isNotNull);
      expect(page.hasFocus(_switch), isTrue);
    });

    for (final (what, control, method) in [
      ('the switch', _switch, 'setDiagnosticsEnabled'),
      ('the folder', _show, 'showDiagnosticsFolder'),
      ('the deletion', _delete, 'deleteDiagnostics'),
    ]) {
      testWidgets('ignore an answer about $what after the page is gone', (
        tester,
      ) async {
        final page = harnessOf(tester);
        final answer = Completer<Object?>();
        page.native.answers[method] = () => answer.future;
        await page.pump();
        await tester.tap(control);
        await tester.pump();

        await page.leave();
        answer.completeError(PlatformException(code: 'E'));
        await tester.pump();

        expect(page.native.argumentsOf(method), hasLength(1));
        expect(tester.takeException(), isNull);
        expect(appToastMessage.value, isNull);
      });
    }

    testWidgets('keep their place while the settings are loading', (
      tester,
    ) async {
      final page = harnessOf(tester);
      final isEnabled = Completer<Object?>();
      page.native.answers['getDiagnosticsEnabled'] = () => isEnabled.future;
      await page.pump();
      final place = tester.getRect(
        find.byKey(const Key('diagnosticLogs-placeholder')),
      );
      final button = tester.getRect(_delete);
      expect(_switch, findsNothing);
      expect(canDelete(tester), isFalse);

      isEnabled.complete(true);
      await tester.pumpAndSettle();

      expect(tester.getRect(_switch), place);
      expect(tester.getRect(_delete), button);
      expect(tester.widget<AppSwitch>(_switch).value, isTrue);
      expect(canDelete(tester), isTrue);
    });

    testWidgets('warn in red under the pointer', (tester) async {
      Color? words() => tester
          .widget<RichText>(
            find.descendant(
              of: find.descendant(
                of: _delete,
                matching: find.text('Delete logs'),
              ),
              matching: find.byType(RichText),
            ),
          )
          .text
          .style
          ?.color;
      await harnessOf(tester).pump();
      final bad = AppPalette.light.bad;
      expect(words(), isNot(bad));

      final mouse = await addMouse(tester);
      await mouse.moveTo(tester.getCenter(_delete));
      await tester.pumpAndSettle();

      expect(words(), bad);
    });
  });

  for (final method in [
    'getDefaultPrompt',
    'getDiagnosticsEnabled',
    'hasDiagnostics',
  ]) {
    testWidgets(
      'can be left before the answer to $method',
      (tester) => harnessOf(tester).leaveBeforeAnswerTo(method),
    );
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final (window, menuFontSize) in [
      (const Size(980, 600), 20.0),
      (const Size(800, 600), 14.0),
    ]) {
      testWidgets('fits into $window in $locale', (tester) async {
        final page = harnessOf(tester, customPrompt: 'Keep it short. ' * 400);
        await page.pump(
          window: window,
          locale: locale,
          menuFontSize: menuFontSize,
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.byType(OutlinedButton).first);
        await tester.pumpAndSettle();

        expect(_editor, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
