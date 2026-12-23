import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/update_service.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';

/// The page of one section of the settings, as the app shows it.
class SettingsPageHarness {
  /// Prepares [section] for somebody who has saved the settings [saved].
  SettingsPageHarness(
    this._tester,
    SettingsSectionId section, {
    Map<String, Object> saved = const {},
  }) : section = ValueNotifier(section) {
    SharedPreferences.setMockInitialValues(saved);
    UpdateService().debugResetSettingsSnapshot();
    native.answers.addAll({
      'checkAccessibilityPermissions': () => true,
      'getAppVersion': () => {
        'version': '1.2.3',
        'build': '45',
        'releaseChannel': 'stable',
      },
      'getAutomaticUpdateChecks': () => true,
      'getDefaultPrompt': () => 'Default prompt.',
      'getDiagnosticsEnabled': () => false,
      'hasDiagnostics': () => true,
    });
    addTearDown(this.section.dispose);
    addTearDown(dismissAppToast);
    addTearDown(UpdateService().debugResetSettingsSnapshot);
  }

  final WidgetTester _tester;

  /// The section that is open.
  final ValueNotifier<SettingsSectionId> section;

  /// Stands in for the native side.
  final NativeSideStub native = NativeSideStub();

  /// Opens the page.
  Future<void> pump({
    Size window = const Size(1180, 720),
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    bool reducesMotion = false,
  }) async {
    _tester.view
      ..devicePixelRatio = 1
      ..physicalSize = window;
    addTearDown(_tester.view.reset);
    final appearance = AppearanceController();
    addTearDown(appearance.dispose);
    await _tester.pumpWidget(
      AppearanceScope(
        controller: appearance,
        child: MaterialApp(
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
          home: SettingsScreen(section: section),
        ),
      ),
    );
    await _tester.pumpAndSettle();
  }

  /// Goes to another app and comes back.
  Future<void> comeBack() async {
    _tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _tester.pumpAndSettle();
  }

  /// Takes the settings away, as when the user goes back to the main screen.
  Future<void> leave() => _tester.pumpWidget(const SizedBox());

  /// Opens the page and leaves it before the native side answers [method].
  Future<void> leaveBeforeAnswerTo(String method) async {
    final answer = Completer<Object?>();
    native.answers[method] = () => answer.future;
    await pump();
    expect(native.argumentsOf(method), hasLength(1));
    await leave();
    answer.complete(null);
    await _tester.pump();
    expect(_tester.takeException(), isNull);
  }

  /// Presses [key] on the keyboard of a Mac, together with [holding].
  Future<void> type(
    LogicalKeyboardKey key, {
    LogicalKeyboardKey? holding,
  }) async {
    if (holding != null) {
      await _tester.sendKeyDownEvent(holding, platform: 'macos');
    }
    await _tester.sendKeyEvent(key, platform: 'macos');
    if (holding != null) {
      await _tester.sendKeyUpEvent(holding, platform: 'macos');
    }
    await _tester.pumpAndSettle();
  }

  /// Goes on with Tab until the control [target] has the focus.
  Future<void> tabTo(Finder target) async {
    for (var i = 0; i < 40 && !hasFocus(target); i++) {
      await type(LogicalKeyboardKey.tab);
    }
    expect(hasFocus(target), isTrue);
  }

  /// Whether something in [control] has the focus of the keyboard.
  bool hasFocus(Finder control) {
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused == null) return false;
    return find
        .descendant(
          of: control,
          matching: find.byElementPredicate((element) => element == focused),
          matchRoot: true,
        )
        .evaluate()
        .isNotEmpty;
  }

  /// The setting that is saved under [key].
  Future<Object?> saved(String key) async =>
      (await SharedPreferences.getInstance()).get(key);
}
