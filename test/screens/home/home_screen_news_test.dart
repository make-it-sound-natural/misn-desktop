import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/constants/shortcut_status.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_field.dart';
import 'package:make_it_sound_natural/screens/home_screen.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/app_toast_layout.dart';
import 'package:make_it_sound_natural/widgets/app_tone_select.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_test_support.dart';

void main() {
  late FakeNative native;

  setUp(() {
    SharedPreferences.setMockInitialValues(readyPreferences);
    native = FakeNative();
  });

  Future<void> pumpHome(WidgetTester tester, {Locale? locale}) async {
    await pumpInApp(tester, const HomeScreen(), locale: locale);
    await tester.pumpAndSettle();
    // A message lives as long as the app, thus longer than a test.
    addTearDown(dismissAppToast);
  }

  Future<void> reportStatus(WidgetTester tester, ShortcutStatus status) async {
    await native.report(MethodChannelMethods.onStatusChanged, status.value);
    await tester.pumpAndSettle();
  }

  /// The title of the open settings page, null on the main screen.
  String? openPage(WidgetTester tester) => tester
      .widgetList<AppSettingsPage>(find.byType(AppSettingsPage))
      .firstOrNull
      ?.title;

  Future<void> goBack(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('settingsNav-rewrite')));
    await tester.pumpAndSettle();
  }

  group('Settings', () {
    testWidgets('open where the user has left them', (tester) async {
      await pumpHome(tester);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(openPage(tester), 'AI Provider');

      await tester.tap(find.byKey(const Key('settingsNav-permissions')));
      await tester.pumpAndSettle();
      await goBack(tester);
      expect(openPage(tester), isNull);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(openPage(tester), 'Permissions');
    });

    testWidgets('come to the front when the menu of the app opens them', (
      tester,
    ) async {
      await pumpHome(tester);

      await native.report(MethodChannelMethods.openSettings);
      await tester.pumpAndSettle();
      await native.report(MethodChannelMethods.openSettings);
      await tester.pumpAndSettle();

      expect(native.calls, contains(MethodChannelMethods.bringToForeground));
      expect(find.byType(SettingsScreen, skipOffstage: false), findsOneWidget);
    });

    testWidgets('open although the style menu is open', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.byType(AppToneSelect));
      await tester.pumpAndSettle();
      expect(find.byType(AppMenuRow<CorrectionVariantKind>), findsWidgets);

      await native.report(MethodChannelMethods.openSettings);
      await tester.pumpAndSettle();

      expect(openPage(tester), 'AI Provider');
      expect(find.byType(AppMenuRow<CorrectionVariantKind>), findsNothing);
    });

    testWidgets('turn to the provider when a rewrite needs one', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        ...readyPreferences,
        'openai_model': '',
      });
      await pumpHome(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsNav-permissions')));
      await tester.pumpAndSettle();
      await goBack(tester);

      await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
      await tester.pump();
      await tester.tap(find.byKey(const Key('rewrite-process')));
      await tester.pumpAndSettle();

      expect(openPage(tester), 'AI Provider');
    });
  });

  testWidgets('⌘↵ starts a run also from the open style menu', (tester) async {
    await pumpHome(tester);
    await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
    await tester.tap(find.byType(AppToneSelect));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await pressWith(
      tester,
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.enter,
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppMenuRow<CorrectionVariantKind>), findsNothing);
    expect(find.text('one balanced'), findsOneWidget);
    expect(
      await SettingsService().getDefaultVariant(),
      CorrectionVariantKind.balanced,
    );
  });

  testWidgets('a style that native does not take goes back', (tester) async {
    await pumpHome(tester);
    CorrectionVariantKind shown() =>
        tester.widget<AppToneSelect>(find.byType(AppToneSelect)).value;
    Future<void> chooseFormal() async {
      await tester.tap(find.byType(AppToneSelect));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Formal').last);
      await tester.pumpAndSettle();
    }

    expect(shown(), CorrectionVariantKind.balanced);
    native.failing.add(MethodChannelMethods.setDefaultVariant);

    await chooseFormal();

    expect(shown(), CorrectionVariantKind.balanced);
    expect(
      await SettingsService().getDefaultVariant(),
      CorrectionVariantKind.balanced,
    );
    final toast = tester.widget<AppToast>(find.byType(AppToast));
    expect(toast.message, 'Could not save the default style. Try again.');
    expect(toast.kind, AppToastKind.error);

    native.failing.clear();
    await chooseFormal();
    expect(shown(), CorrectionVariantKind.formal);
    expect(appToastMessage.value, isNull, reason: 'it is no longer true');
  });

  group('The setup bar', () {
    testWidgets('comes back after the settings have been open', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        ...readyPreferences,
        'openai_model': '',
      });
      await pumpHome(tester);
      expect(find.text('Configure'), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Configure'), findsNothing);

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await goBack(tester);
      expect(find.text('Configure'), findsOneWidget);
    });

    testWidgets('is not there while the provider works', (tester) async {
      await pumpHome(tester);

      expect(find.text('Configure'), findsNothing);
    });
  });

  group('A message', () {
    testWidgets('tells what a shortcut has done to the context', (
      tester,
    ) async {
      await pumpHome(tester);

      await reportStatus(tester, ShortcutStatus.contextAppended);
      expect(find.text('Context appended'), findsOneWidget);

      await reportStatus(tester, ShortcutStatus.contextReplaced);
      expect(find.text('Context replaced'), findsOneWidget);
      expect(find.text('Context appended'), findsNothing);
    });

    testWidgets('does not wait for the user of another app', (tester) async {
      await pumpHome(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );

      await reportStatus(tester, ShortcutStatus.contextAppended);

      expect(find.text('Context appended'), findsNothing);
    });

    testWidgets('that explains a result waits for the user', (tester) async {
      await pumpHome(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await native.report(MethodChannelMethods.onTextCaptured, 'one');
      await native.report(
        MethodChannelMethods.onVariantsGenerated,
        markedVariants('one'),
      );
      await native.report(MethodChannelMethods.onSuccess);
      await native.report(
        MethodChannelMethods.onScreenshotSkipped,
        'permission',
      );
      await tester.pumpAndSettle();
      expect(appToastMessage.value, isNull);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(appToastMessage.value, startsWith('No screenshot attached'));

      // It is told once.
      dismissAppToast();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(appToastMessage.value, isNull);
    });

    testWidgets('that explains an older result is not told any more', (
      tester,
    ) async {
      await pumpHome(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await native.report(MethodChannelMethods.onTextCaptured, 'one');
      await native.report(
        MethodChannelMethods.onVariantsGenerated,
        markedVariants('one'),
      );
      await native.report(
        MethodChannelMethods.onStatusChanged,
        ShortcutStatus.windowChanged.value,
      );
      await native.report(MethodChannelMethods.onTextCaptured, 'two');
      await native.report(
        MethodChannelMethods.onVariantsGenerated,
        markedVariants('two'),
      );
      await tester.pumpAndSettle();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(appToastMessage.value, isNull);
    });

    testWidgets('about a refused key leads to the provider', (tester) async {
      await pumpHome(tester);
      await native.report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'auth',
        'message': 'No such key',
        'provider': 'openrouter',
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('Check API key'));
      await tester.pumpAndSettle();

      expect(openPage(tester), 'AI Provider');
      expect(appToastMessage.value, isNull);
    });

    testWidgets('about a missing language leads to the languages', (
      tester,
    ) async {
      await pumpHome(tester);
      await native.report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'language',
        'message': 'Choose a target language before rewriting.',
      });
      await tester.pumpAndSettle();
      expect(openPage(tester), isNull);
      expect(
        appToastMessage.value,
        'Error: No target language has been chosen yet',
      );

      await tester.tap(find.text('Choose Target Language'));
      await tester.pumpAndSettle();

      expect(openPage(tester), 'Language');
      expect(appToastMessage.value, isNull);
    });

    testWidgets('about a missing language goes when one is chosen', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        ...readyPreferences,
        'target_profile_selection_confirmed': false,
      });
      await pumpHome(tester);
      await native.report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'language',
        'message': 'Choose a target language before rewriting.',
      });
      await tester.pumpAndSettle();
      expect(appToastMessage.value, startsWith('Error: No target language'));
      // The title of the dialog, and no button that leads to the same.
      expect(find.text('Choose Target Language'), findsOneWidget);

      await tester.tap(find.text('British English'));
      await tester.pumpAndSettle();

      expect(appToastMessage.value, isNull);
      expect(openPage(tester), isNull);
    });

    testWidgets('about the missing permission can be found when it is given', (
      tester,
    ) async {
      await pumpHome(tester);
      await native.report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'access',
      });
      await tester.pumpAndSettle();
      expect(appToastMessage.value, isNotNull);

      dismissAppToast(subject: RewriteFailureReason.access);
      expect(appToastMessage.value, isNull);
    });

    testWidgets('about a failure waits, also for the user of another app', (
      tester,
    ) async {
      await pumpHome(tester);
      final answer = Completer<String>();
      native.generate = (_) => answer.future;
      await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
      await tester.pump();
      await tester.tap(find.byKey(const Key('rewrite-process')));
      await tester.pump();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      answer.completeError(
        PlatformException(code: 'API_ERROR', message: 'Down'),
      );
      await tester.pumpAndSettle();

      expect(appToastMessage.value, startsWith('Error: '));
    });

    testWidgets('about a failure covers no field when it has several lines', (
      tester,
    ) async {
      await pumpHome(tester);
      await native.report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'other',
        'message': 'No such model. ' * 9,
      });
      await tester.pumpAndSettle();

      final message = tester.getRect(find.byType(AppToast));
      final field = tester.getRect(find.byType(RewriteField).last);
      expect(message.height, greaterThan(36));
      expect(message.top, field.bottom + AppToastLayout.rim);
    });

    testWidgets('keeps the words of the provider together in an Arabic app', (
      tester,
    ) async {
      await pumpHome(tester, locale: const Locale('ar'));
      await native.report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'other',
        'message': 'No such model.',
      });
      await tester.pumpAndSettle();

      expect(appToastMessage.value, endsWith(isolated('No such model.')));
    });

    testWidgets('about an applied style has the colour of the style', (
      tester,
    ) async {
      await pumpHome(tester);
      // The window rewrites the text that the shortcut has pasted.
      await native.report(MethodChannelMethods.onTextCaptured, 'one');
      await native.report(
        MethodChannelMethods.onVariantsGenerated,
        markedVariants('one'),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
      await tester.pump();
      await tester.tap(find.byKey(const Key('rewrite-process')));
      await tester.pumpAndSettle();

      AppToast message() => tester.widget(find.byType(AppToast));
      await tester.tap(find.byTooltip('Copy').last);
      await tester.pumpAndSettle();
      expect(message().message, 'Copied to clipboard');
      expect(message().tone, isNull);

      for (final (isReplaced, words) in [
        (false, 'Copied to clipboard'),
        (true, 'Concise applied — copied to clipboard'),
      ]) {
        native.answers[MethodChannelMethods.replaceTextInOriginalApp] =
            isReplaced;
        await tester.tap(find.text('Apply').last);
        await tester.pumpAndSettle();
        expect(message().message, words);
        expect(message().tone, CorrectionVariantKind.concise);
      }
    });

    testWidgets('goes when the next run begins', (tester) async {
      await pumpHome(tester);
      await reportStatus(tester, ShortcutStatus.contextAppended);

      await tester.enterText(find.byKey(const Key('rewrite-source')), 'one');
      await tester.pump();
      await tester.tap(find.byKey(const Key('rewrite-process')));
      await tester.pumpAndSettle();

      expect(appToastMessage.value, isNull);
    });
  });
}
