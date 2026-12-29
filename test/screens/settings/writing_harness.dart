import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';

import 'settings_page_harness.dart';

/// The rows of choices on the page Writing.
const styleField = Key('preferences-defaultVariant');
const screenshotField = Key('screenshotContextModeField');
const contextField = Key('accessibilityContextModeField');

/// The page Writing, as the app shows it.
class WritingPage extends SettingsPageHarness {
  WritingPage._(
    this._tester, {
    required super.saved,
    required this.permission,
  }) : super(_tester, SettingsSectionId.writing) {
    native.answers[MethodChannelMethods.checkScreenRecordingPermission] =
        _status;
    const launcher = MethodChannel('plugins.flutter.io/url_launcher');
    final messenger = _tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(launcher, (call) async {
        final arguments = call.arguments as Map<Object?, Object?>;
        launched.add(arguments['url']! as String);
        return opensSettings;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(launcher, null));
  }

  /// Opens the page for somebody who has saved the settings [saved].
  static Future<WritingPage> open(
    WidgetTester tester, {
    Map<String, Object> saved = const {},
    String permission = 'granted',
    Size window = const Size(1180, 720),
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    bool reducesMotion = false,
  }) async {
    final page = WritingPage._(tester, saved: saved, permission: permission);
    await page.pump(
      window: window,
      locale: locale,
      menuFontSize: menuFontSize,
      reducesMotion: reducesMotion,
    );
    return page;
  }

  final WidgetTester _tester;

  /// What macOS says about Screen Recording.
  String permission;

  /// The panes of System Settings that the app has asked for.
  final List<String> launched = [];

  /// Whether System Settings opens.
  bool opensSettings = true;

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

  /// Whether the control with the words [control] on it has the focus.
  @override
  bool hasFocus(Finder control) =>
      Focus.of(_tester.element(control)).hasPrimaryFocus;
}
