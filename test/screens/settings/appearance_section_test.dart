import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';

const _menuSlider = Key('appearance-menuFontSize');
const _editorSlider = Key('appearance-editorFontSize');
const _menuSample = 'Labels and buttons look like this.';
const _editorSample = 'Text in the fields and in every style looks like this.';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NativeSideStub();
  });

  testWidgets('the page gets a new size when the slider is let go', (
    tester,
  ) async {
    final page = await _Page.pump(tester);
    final title = find.text('Menu font size');
    final before = tester.getSize(title);
    final sample = tester.getSize(find.text(_menuSample));

    final mouse = await page.takeThumb(_menuSlider);
    await mouse.moveBy(const Offset(300, 0));
    await tester.pump();

    expect(page.preferences.menuFontSize, 14);
    expect(tester.getSize(title), before);
    expect(
      tester.getSize(find.text(_menuSample)).width,
      greaterThan(sample.width),
      reason: 'the sample shows the size that it is going to be',
    );

    await mouse.up();
    await tester.pumpAndSettle();

    expect(page.preferences.menuFontSize, greaterThan(14));
    expect(tester.getSize(title).width, greaterThan(before.width));
  });

  testWidgets('the sample of the menus is as large as their text', (
    tester,
  ) async {
    await _Page.pump(tester, menuFontSize: 20);

    double sizeOf(String text) => tester
        .renderObject<RenderParagraph>(find.text(text))
        .text
        .style!
        .fontSize!;
    expect(sizeOf(_menuSample), closeTo(13.5 * 20 / 14, 0.01));
    expect(sizeOf(_editorSample), 14);
  });

  testWidgets('the size of the editor follows the slider at once', (
    tester,
  ) async {
    final page = await _Page.pump(tester);
    final sample = tester.getSize(find.text(_editorSample));

    final mouse = await page.takeThumb(_editorSlider);
    await mouse.moveBy(const Offset(300, 0));
    await tester.pump();

    expect(page.preferences.editorFontSize, greaterThan(14));
    expect(
      tester.getSize(find.text(_editorSample)).width,
      greaterThan(sample.width),
    );
    await mouse.up();
  });

  testWidgets('everything can be done with the keyboard', (tester) async {
    final page = await _Page.pump(tester, menuFontSize: 16);
    addTearDown(dismissAppToast);
    final reset = find.byKey(const Key('appearance-reset'));

    await page.tabTo(find.byKey(const Key('appearanceTheme-system')));
    await page.press(LogicalKeyboardKey.arrowRight);
    expect(page.preferences.themeMode, AppearanceThemeMode.light);

    await page.tabTo(find.byKey(_menuSlider));
    await page.press(LogicalKeyboardKey.arrowRight);
    expect(page.preferences.menuFontSize, 17);

    await page.tabTo(find.byKey(_editorSlider));
    await page.press(LogicalKeyboardKey.end);
    expect(page.preferences.editorFontSize, 24);

    await page.tabTo(reset);
    await page.press(LogicalKeyboardKey.enter);
    expect(page.preferences.themeMode, AppearanceThemeMode.system);
    expect(page.preferences.menuFontSize, 14);
    expect(page.preferences.editorFontSize, 14);
    expect(appToastMessage.value, 'Appearance reset');
    expect(
      tester.widget<AppToast>(find.byType(AppToast)).kind,
      AppToastKind.success,
    );
    expect(_hasFocus(reset), isTrue);
  });

  testWidgets('says nothing when the page is gone before the reset is saved', (
    tester,
  ) async {
    final settings = _SlowSettings();
    final page = await _Page.pump(tester, settings: settings);
    final save = settings.wait();

    await tester.tap(find.byKey(const Key('appearance-reset')));
    page.section.value = SettingsSectionId.shortcuts;
    await tester.pumpAndSettle();
    save.complete();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(appToastMessage.value, isNull);
  });

  for (final (change, press) in [
    ('theme', const Key('appearanceTheme-dark')),
    ('reset', const Key('appearance-reset')),
  ]) {
    testWidgets('says that a $change could not be saved', (tester) async {
      final settings = _SlowSettings();
      final page = await _Page.pump(tester, settings: settings);
      addTearDown(dismissAppToast);
      final save = settings.wait();

      await tester.tap(find.byKey(press));
      save.completeError(Exception('The disk is full'));
      await tester.pumpAndSettle();

      expect(
        appToastMessage.value,
        'Could not save the appearance. Try again.',
      );
      expect(page.preferences.themeMode, isNot(AppearanceThemeMode.light));
    });
  }

  testWidgets('an error goes when the next change is saved', (tester) async {
    final settings = _SlowSettings();
    await _Page.pump(tester, settings: settings);
    final failing = settings.wait();
    await tester.tap(find.byKey(const Key('appearanceTheme-dark')));
    failing.completeError(Exception('full'));
    await tester.pumpAndSettle();
    expect(appToastMessage.value, isNotNull);

    final working = settings.wait();
    await tester.tap(find.byKey(const Key('appearanceTheme-light')));
    working.complete();
    await tester.pumpAndSettle();

    expect(appToastMessage.value, isNull);
  });

  testWidgets('a size stands before its unit in Arabic, too', (tester) async {
    await _Page.pump(tester, locale: const Locale('ar'));

    final value = find.descendant(
      of: find.byKey(_menuSlider),
      matching: find.textContaining('14'),
    );
    final paragraph = tester.renderObject<RenderParagraph>(value);
    final text = paragraph.text.toPlainText();
    double leftOf(String part) {
      final at = text.indexOf(part);
      return paragraph
          .getBoxesForSelection(
            TextSelection(baseOffset: at, extentOffset: at + part.length),
          )
          .first
          .left;
    }

    expect(leftOf('14'), lessThan(leftOf('px')));
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('fits into a small window with large words, $locale', (
      tester,
    ) async {
      await _Page.pump(
        tester,
        locale: locale,
        window: const Size(800, 600),
        menuFontSize: 20,
        editorFontSize: 24,
      );
      expect(tester.takeException(), isNull);
    });
  }
}

/// Whether something in [control] has the focus.
bool _hasFocus(Finder control) => find
    .descendant(
      of: control,
      matching: find.byElementPredicate(
        (part) => part == FocusManager.instance.primaryFocus?.context,
      ),
    )
    .evaluate()
    .isNotEmpty;

/// The settings with the page Appearance, as the app shows them.
class _Page {
  _Page._(this._tester, this._controller, this.section);

  static Future<_Page> pump(
    WidgetTester tester, {
    Size window = const Size(1180, 720),
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    double editorFontSize = 14,
    SettingsService? settings,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = window;
    addTearDown(tester.view.reset);
    final controller = AppearanceController(settingsService: settings);
    addTearDown(controller.dispose);
    await controller.setMenuFontSize(menuFontSize);
    await controller.setEditorFontSize(editorFontSize);
    final section = ValueNotifier(SettingsSectionId.appearance);
    addTearDown(section.dispose);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => AppearanceScope(
          controller: controller,
          child: MaterialApp(
            theme: AppTheme.light(
              menuFontSize: controller.preferences.menuFontSize,
            ),
            darkTheme: AppTheme.dark(
              menuFontSize: controller.preferences.menuFontSize,
            ),
            themeMode: controller.themeMode,
            themeAnimationStyle: AnimationStyle.noAnimation,
            locale: locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: SettingsScreen(section: section),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppSettingsPage), findsOneWidget);
    return _Page._(tester, controller, section);
  }

  final WidgetTester _tester;
  final AppearanceController _controller;

  /// The section that is open.
  final ValueNotifier<SettingsSectionId> section;

  AppearancePreferences get preferences => _controller.preferences;

  Future<void> press(LogicalKeyboardKey key) async {
    await _tester.sendKeyEvent(key);
    await _tester.pumpAndSettle();
  }

  /// Goes on with Tab until [control] has the focus.
  Future<void> tabTo(Finder control) async {
    for (var i = 0; i < 20 && !_hasFocus(control); i++) {
      await press(LogicalKeyboardKey.tab);
    }
    expect(_hasFocus(control), isTrue);
  }

  /// Presses the mouse on the wave of [slider], which puts the thumb there.
  Future<TestGesture> takeThumb(Key slider) async {
    final place =
        _tester.getTopLeft(find.byKey(slider)) + const Offset(200, 24);
    return _tester.startGesture(place, kind: PointerDeviceKind.mouse);
  }
}

/// Saves the appearance only when it is told to.
class _SlowSettings extends SettingsService {
  Completer<void>? _save;

  Completer<void> wait() => _save = Completer();

  @override
  Future<void> setAppearancePreferences(AppearancePreferences preferences) =>
      _save?.future ?? super.setAppearancePreferences(preferences);
}
