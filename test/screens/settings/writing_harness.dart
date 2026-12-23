import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';

/// The rows of choices on the page Writing.
const styleField = Key('preferences-defaultVariant');
const screenshotField = Key('screenshotContextModeField');
const contextField = Key('accessibilityContextModeField');

/// The settings with the page Writing, as the app shows them.
class WritingPage {
  WritingPage._(this._tester);

  /// Opens the page for somebody who has saved the settings [saved].
  static Future<WritingPage> pump(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
    String permission = 'granted',
    Size window = const Size(1180, 720),
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    bool reducesMotion = false,
  }) async {
    final page = WritingPage._(tester)..permission = permission;
    addTearDown(page.section.dispose);
    SharedPreferences.setMockInitialValues(saved);
    page.native.answers.addAll({
      MethodChannelMethods.checkAccessibilityPermissions: () => true,
      MethodChannelMethods.checkScreenRecordingPermission: page._status,
      MethodChannelMethods.requestScreenRecordingPermission: page._status,
    });
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = window;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: menuFontSize),
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, app) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(disableAnimations: reducesMotion),
          child: app!,
        ),
        home: SettingsScreen(section: page.section),
      ),
    );
    await tester.pumpAndSettle();
    return page;
  }

  final WidgetTester _tester;

  /// Stands in for macOS.
  final NativeSideStub native = NativeSideStub();

  /// What macOS says about Screen Recording.
  late String permission;

  /// The section that is open.
  final ValueNotifier<SettingsSectionId> section = ValueNotifier(
    SettingsSectionId.writing,
  );

  Object? _status() => {'status': permission};

  /// What the list of sections knows.
  SettingsStatus get status => _tester
      .widget<SettingsStatusScope>(find.byType(SettingsStatusScope))
      .notifier!;

  /// The choice [label] of the row [field].
  Finder choice(Key field, String label) =>
      find.descendant(of: find.byKey(field), matching: find.text(label));

  /// The words on the choices of [field] that are chosen.
  List<String?> chosen(Key field) => [
    for (final text in _tester.widgetList<Text>(
      find.descendant(
        of: find.descendant(
          of: find.byKey(field),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Semantics && (widget.properties.checked ?? false),
          ),
        ),
        matching: find.byType(Text),
      ),
    ))
      text.data,
  ];

  /// Clicks on the choice [label] of [field].
  Future<void> choose(Key field, String label) async {
    await _tester.ensureVisible(choice(field, label));
    await _tester.tap(choice(field, label));
    await _tester.pumpAndSettle();
  }

  /// Clicks on the button [label].
  Future<void> press(String label) async {
    await _tester.tap(find.text(label));
    await _tester.pumpAndSettle();
  }

  /// Presses a key.
  Future<void> type(LogicalKeyboardKey key) async {
    await _tester.sendKeyEvent(key);
    await _tester.pumpAndSettle();
  }

  /// Goes on with Tab until the control with the [words] has the focus.
  Future<void> tabTo(Finder words) async {
    for (var i = 0; i < 30 && !hasFocus(words); i++) {
      await type(LogicalKeyboardKey.tab);
    }
    expect(hasFocus(words), isTrue);
  }

  /// Whether the control with the [words] on it has the focus.
  bool hasFocus(Finder words) =>
      Focus.of(_tester.element(words)).hasPrimaryFocus;

  /// The setting that is saved under [key].
  Future<Object?> saved(String key) async =>
      (await SharedPreferences.getInstance()).get(key);
}
