import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/settings/preferences_section.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_tone_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';
import '../../widgets/control_harness.dart';
import 'writing_harness.dart';

const _style = 'default_variant';
const _contextMode = 'accessibility_context_mode';

const String _tellStyle = MethodChannelMethods.setDefaultVariant;
const String _tellContextMode =
    MethodChannelMethods.setAccessibilityContextMode;

const _question = 'Send nearby text?';

void main() {
  group('default style', () {
    testWidgets('is saved, and everybody hears of it', (tester) async {
      final page = await WritingPage.pump(tester, saved: {_style: 'Casual'});
      expect(page.chosen(styleField), ['Casual']);
      expect(page.status.defaultVariant, CorrectionVariantKind.casual);
      final heard = page.native.argumentsOf(_tellStyle).length;

      await page.choose(styleField, 'Concise');

      expect(page.chosen(styleField), ['Concise']);
      expect(await page.saved(_style), 'Concise');
      expect(page.native.argumentsOf(_tellStyle).skip(heard), ['Concise']);
      expect(
        page.status.defaultVariant,
        CorrectionVariantKind.concise,
        reason: 'the list of sections shows its colour',
      );
    });

    testWidgets('stays as it is after a click on it', (tester) async {
      final page = await WritingPage.pump(tester);
      final heard = page.native.argumentsOf(_tellStyle).length;

      await page.choose(styleField, 'Balanced');

      expect(page.chosen(styleField), ['Balanced']);
      expect(await page.saved(_style), isNull);
      expect(page.native.argumentsOf(_tellStyle), hasLength(heard));
    });

    testWidgets('is Balanced when the saved one is unknown', (tester) async {
      final page = await WritingPage.pump(tester, saved: {_style: 'Rude'});

      expect(page.chosen(styleField), ['Balanced']);
    });

    testWidgets('can be picked with the arrows', (tester) async {
      final page = await WritingPage.pump(tester);

      await page.tabTo(page.choice(styleField, 'Balanced'));
      await page.type(LogicalKeyboardKey.arrowRight);

      expect(page.chosen(styleField), [isNot('Balanced')]);
      expect(await page.saved(_style), page.chosen(styleField).single);
    });
  });

  group('app context', () {
    testWidgets('changes at once, in the order of the clicks', (tester) async {
      final page = await WritingPage.pump(
        tester,
        window: const Size(1180, 900),
      );

      for (final label in ['Field text', 'Off', 'Field text']) {
        await tester.tap(page.choice(contextField, label));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      expect(page.chosen(contextField), ['Field text']);
      expect(await page.saved(_contextMode), 'field');
      expect(page.native.argumentsOf(_tellContextMode), [
        'field',
        'off',
        'field',
      ]);
    });

    testWidgets('asks once before it reads nearby text', (tester) async {
      final page = await WritingPage.pump(
        tester,
        saved: {_contextMode: 'field'},
        window: const Size(1180, 900),
      );
      final nearby = tester.getCenter(
        page.choice(contextField, 'Field and nearby text'),
      );

      await tester.tapAt(nearby);
      await tester.tapAt(nearby);
      await tester.pumpAndSettle();
      expect(find.text(_question), findsOneWidget);
      await page.press('Cancel');
      expect(find.text(_question), findsNothing);
      expect(page.chosen(contextField), ['Field text']);
      expect(await page.saved(_contextMode), 'field');

      await tester.tapAt(nearby);
      await tester.pumpAndSettle();
      await page.type(LogicalKeyboardKey.enter);
      expect(page.chosen(contextField), ['Field and nearby text']);
      expect(await page.saved(_contextMode), 'fieldAndNearby');
      expect(
        page.native.argumentsOf(_tellContextMode).last,
        'fieldAndNearby',
      );
    });

    testWidgets('a key that comes with the question changes nothing', (
      tester,
    ) async {
      final page = await WritingPage.pump(
        tester,
        saved: {_contextMode: 'field'},
      );
      await page.tabTo(page.choice(contextField, 'Field text'));

      // Both come before the next frame.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await page.press('Cancel');

      expect(page.chosen(contextField), ['Field text']);
      expect(await page.saved(_contextMode), 'field');
    });

    testWidgets('is saved when the page is gone before the answer', (
      tester,
    ) async {
      final page = await WritingPage.pump(tester);
      await page.choose(contextField, 'Field and nearby text');
      page.section.value = SettingsSectionId.about;
      await tester.pumpAndSettle();

      await page.press('Enable');

      expect(tester.takeException(), isNull);
      expect(await page.saved(_contextMode), 'fieldAndNearby');
    });
  });

  testWidgets('what is chosen before the settings are read stays', (
    tester,
  ) async {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      tester.widget<AppTonePicker>(find.byKey(styleField)).onChanged!(
        CorrectionVariantKind.formal,
      );
      tester
          .widget<AppSegmentedControl<AccessibilityContextMode>>(
            find.byKey(contextField),
          )
          .onChanged!(AccessibilityContextMode.field);
    });
    final page = await WritingPage.pump(tester, saved: {_style: 'Casual'});

    expect(page.chosen(styleField), ['Formal']);
    expect(await page.saved(_style), 'Formal');
    expect(page.chosen(contextField), ['Field text']);
    expect(await page.saved(_contextMode), 'field');
  });

  for (final (permission, savedAs, note) in [
    ('granted', 'screenshot_context_mode', findsNothing),
    ('manualGrantRequired', 'pending_screenshot_context_mode', findsOneWidget),
  ]) {
    testWidgets('nothing slides or unfolds at the start, $permission', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({
        _style: 'Casual',
        savedAs: 'fullScreen',
        _contextMode: 'fieldAndNearby',
      });
      NativeSideStub().answers[MethodChannelMethods
          .checkScreenRecordingPermission] = () => {
        'status': permission,
      };

      await pumpControl(
        tester,
        const SingleChildScrollView(child: PreferencesSettingsSection()),
      );
      await tester.pump();

      expect(find.byType(AppNote), note);
      expect(tester.hasRunningAnimations, isFalse);
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    for (final window in const [Size(800, 600), Size(980, 600)]) {
      testWidgets('fits into ${window.width} px with large words, $locale', (
        tester,
      ) async {
        final page = await WritingPage.pump(
          tester,
          saved: {'pending_screenshot_context_mode': 'activeApplication'},
          permission: 'manualGrantRequired',
          window: window,
          locale: locale,
          menuFontSize: 20,
        );
        expect(find.byType(AppNote), findsOneWidget);

        await tester.ensureVisible(find.byKey(contextField));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(page.status.isScreenshotWaiting, isTrue);
      });
    }
  }
}
