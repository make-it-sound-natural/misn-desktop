import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/settings/settings_section_id.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/shortcut_change_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/native_side_stub.dart';
import '../../widgets/control_harness.dart';

void main() {
  const cmd = LogicalKeyboardKey.metaLeft;
  const shift = LogicalKeyboardKey.shiftLeft;
  const enter = LogicalKeyboardKey.enter;

  final recorder = find.byType(ShortcutChangeDialog);
  final changeCorrection = find.byKey(const Key('shortcuts-change-correction'));
  final changeReplace = find.byKey(const Key('shortcuts-change-replace'));
  final changeAppend = find.byKey(const Key('shortcuts-change-append'));
  final reset = find.byKey(const Key('shortcuts-reset'));

  late NativeSideStub native;
  late ValueNotifier<SettingsSectionId> section;

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'app_shortcut': 'cmd+shift+a',
      'app_shortcut_replace': 'cmd+shift+b',
      'app_shortcut_append': 'cmd+shift+c',
    });
    native = NativeSideStub();
    native.answers.addAll({
      MethodChannelMethods.checkAccessibilityPermissions: () => true,
      MethodChannelMethods.validateShortcut: () => {'isValid': true},
    });
    addTearDown(dismissAppToast);
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    Size window = const Size(1180, 720),
    double menuFontSize = 14,
    Locale locale = const Locale('en'),
  }) async {
    section = ValueNotifier(SettingsSectionId.shortcuts);
    addTearDown(section.dispose);
    await pumpControl(
      tester,
      SizedBox.expand(child: SettingsScreen(section: section)),
      window: window,
      menuFontSize: menuFontSize,
      locale: locale,
    );
    await tester.pumpAndSettle();
  }

  /// The shortcuts in the three rows, from the top.
  List<String> shownKeys(WidgetTester tester) => [
    for (final caps in tester.widgetList<AppKeyCaps>(find.byType(AppKeyCaps)))
      if (caps.isBig) caps.keys.join(),
  ];

  Future<List<String?>> savedKeys() async {
    final prefs = await SharedPreferences.getInstance();
    return [
      prefs.getString('app_shortcut'),
      prefs.getString('app_shortcut_replace'),
      prefs.getString('app_shortcut_append'),
    ];
  }

  Future<void> press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final key in keys) {
      await tester.sendKeyDownEvent(key, platform: 'macos');
    }
    for (final key in keys.reversed) {
      await tester.sendKeyUpEvent(key, platform: 'macos');
    }
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder button) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  /// What changes the shortcuts on the native side, in order.
  List<(String, Object?)> changesOf(NativeSideStub native) => [
    for (final call in native.calls)
      if (const {
        MethodChannelMethods.disableShortcuts,
        MethodChannelMethods.updateShortcut,
        MethodChannelMethods.updateReplaceShortcut,
        MethodChannelMethods.updateAppendShortcut,
      }.contains(call.method))
        (call.method, call.arguments),
  ];

  testWidgets('shows the saved keys, and the keys of the styles', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    expect(shownKeys(tester), ['⌘⇧A', '⌘⇧B', '⌘⇧C']);
    for (final (keys, style) in const [
      ('⌥1', 'Balanced'),
      ('⌥2', 'Casual'),
      ('⌥3', 'Formal'),
      ('⌥4', 'Concise'),
    ]) {
      expect(find.text(keys), findsOneWidget);
      expect(find.bySemanticsLabel('$keys\n$style'), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('every key has one cap with the sign that macOS gives it', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'app_shortcut': 'cmd+f5',
      'app_shortcut_replace': 'cmd+shift+arrow left',
      'app_shortcut_append': 'ctrl+shift+backspace',
    });
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    for (final (shortcut, cap) in const [
      ('⌘F5', 'F5'),
      ('⌘⇧←', '←'),
      ('⌃⇧⌫', '⌫'),
    ]) {
      expect(find.text(cap), findsOneWidget);
      expect(find.bySemanticsLabel(shortcut), findsOneWidget);
    }
    semantics.dispose();
  });

  testWidgets('a new shortcut is saved, works at once and is shown', (
    tester,
  ) async {
    for (final (button, method, keys, expected) in [
      (
        changeCorrection,
        MethodChannelMethods.updateShortcut,
        LogicalKeyboardKey.keyX,
        ['⌘⇧X', '⌘⇧B', '⌘⇧C'],
      ),
      (
        changeReplace,
        MethodChannelMethods.updateReplaceShortcut,
        LogicalKeyboardKey.keyY,
        ['⌘⇧X', '⌘⇧Y', '⌘⇧C'],
      ),
      (
        changeAppend,
        MethodChannelMethods.updateAppendShortcut,
        LogicalKeyboardKey.keyZ,
        ['⌘⇧X', '⌘⇧Y', '⌘⇧Z'],
      ),
    ]) {
      await pumpPage(tester);
      await tap(tester, button);
      await press(tester, [cmd, shift, keys]);
      native.calls.clear();
      await press(tester, [enter]);

      final saved = 'cmd+shift+${keys.keyLabel.toLowerCase()}';
      expect(changesOf(native), [(method, saved)]);
      expect(shownKeys(tester), expected);
      expect(await savedKeys(), contains(saved));
      expect(appToastMessage.value, 'Shortcut saved successfully');
      dismissAppToast();
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    }
    expect(await savedKeys(), ['cmd+shift+x', 'cmd+shift+y', 'cmd+shift+z']);
  });

  testWidgets('a cancelled change leaves everything as it was', (
    tester,
  ) async {
    await pumpPage(tester);
    await tap(tester, changeReplace);
    await press(tester, [cmd, shift, LogicalKeyboardKey.keyX]);
    // A click beside it must not throw the keys away.
    await tester.tapAt(const Offset(1100, 40));
    await tester.pumpAndSettle();
    expect(recorder, findsOneWidget);
    native.calls.clear();
    await press(tester, [LogicalKeyboardKey.escape]);

    expect(recorder, findsNothing);
    expect(changesOf(native), isEmpty);
    expect(shownKeys(tester), ['⌘⇧A', '⌘⇧B', '⌘⇧C']);
    expect(await savedKeys(), ['cmd+shift+a', 'cmd+shift+b', 'cmd+shift+c']);
    expect(appToastMessage.value, isNull);
  });

  testWidgets('the shortcut is saved also when the page has changed', (
    tester,
  ) async {
    await pumpPage(tester);
    await tap(tester, changeCorrection);
    await press(tester, [cmd, shift, LogicalKeyboardKey.keyX]);
    // The menu bar opens another section below the dialog.
    section.value = SettingsSectionId.about;
    await tester.pumpAndSettle();
    await press(tester, [enter]);

    expect(tester.takeException(), isNull);
    expect(recorder, findsNothing);
    expect(changesOf(native).last, (
      MethodChannelMethods.updateShortcut,
      'cmd+shift+x',
    ));
    section.value = SettingsSectionId.shortcuts;
    await tester.pumpAndSettle();
    expect(shownKeys(tester), ['⌘⇧X', '⌘⇧B', '⌘⇧C']);
  });

  testWidgets('a reset first takes the keys from all shortcuts', (
    tester,
  ) async {
    // Each has the default keys of another one. macOS would refuse them.
    SharedPreferences.setMockInitialValues({
      'app_shortcut': AppDefaults.replaceShortcut,
      'app_shortcut_replace': AppDefaults.appendShortcut,
      'app_shortcut_append': AppDefaults.correctionShortcut,
    });
    await pumpPage(tester);
    native.calls.clear();
    await tap(tester, reset);
    expect(changesOf(native), isEmpty);
    await tap(tester, find.widgetWithText(FilledButton, 'Reset Shortcuts'));

    expect(changesOf(native), [
      (MethodChannelMethods.disableShortcuts, null),
      (MethodChannelMethods.updateShortcut, AppDefaults.correctionShortcut),
      (MethodChannelMethods.updateReplaceShortcut, AppDefaults.replaceShortcut),
      (MethodChannelMethods.updateAppendShortcut, AppDefaults.appendShortcut),
    ]);
    expect(shownKeys(tester), ['⌘⇧K', '⌘⇧J', '⌘⇧L']);
    expect(await savedKeys(), [
      AppDefaults.correctionShortcut,
      AppDefaults.replaceShortcut,
      AppDefaults.appendShortcut,
    ]);
    expect(appToastMessage.value, 'Shortcuts reset to default');
  });

  testWidgets('a reset leaves no shortcut off when a call fails', (
    tester,
  ) async {
    native.answers[MethodChannelMethods.updateReplaceShortcut] = () =>
        throw PlatformException(code: 'ERROR');
    await pumpPage(tester);
    await tap(tester, reset);
    native.calls.clear();
    await tap(tester, find.widgetWithText(FilledButton, 'Reset Shortcuts'));

    expect(changesOf(native), hasLength(4));
    expect(native.calls.last.method, MethodChannelMethods.enableShortcuts);
  });

  testWidgets('a cancelled reset changes nothing', (tester) async {
    await pumpPage(tester);
    native.calls.clear();
    await tap(tester, reset);
    await tap(tester, find.widgetWithText(OutlinedButton, 'Cancel'));

    expect(changesOf(native), isEmpty);
    expect(shownKeys(tester), ['⌘⇧A', '⌘⇧B', '⌘⇧C']);
    expect(await savedKeys(), ['cmd+shift+a', 'cmd+shift+b', 'cmd+shift+c']);
  });

  testWidgets('a double click opens the recorder only once', (tester) async {
    await pumpPage(tester);
    await tester.tap(changeCorrection);
    await tester.tap(changeCorrection, warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(changeCorrection, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(recorder, findsOneWidget);

    await press(tester, [LogicalKeyboardKey.escape]);
    expect(recorder, findsNothing);
  });

  testWidgets('the keyboard reaches every button and comes back to it', (
    tester,
  ) async {
    await pumpPage(tester);

    bool hasFocus(Finder button) => Focus.of(
      tester.element(
        find.descendant(of: button, matching: find.byType(Text)).first,
      ),
    ).hasPrimaryFocus;
    Future<void> tabTo(Finder button) async {
      for (var i = 0; i < 20 && !hasFocus(button); i++) {
        await press(tester, [LogicalKeyboardKey.tab]);
      }
      expect(hasFocus(button), isTrue);
    }

    for (final button in [changeCorrection, changeReplace, changeAppend]) {
      await tabTo(button);
      await press(tester, [enter]);
      expect(recorder, findsOneWidget);
      await press(tester, [LogicalKeyboardKey.escape]);
      expect(recorder, findsNothing);
      expect(hasFocus(button), isTrue);
    }
    await tabTo(reset);
  });

  testWidgets('every button says which shortcut it changes', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpPage(tester);

    for (final name in ['Correction', 'Replace Context', 'Append Context']) {
      expect(
        tester.getSemantics(find.bySemanticsLabel('Change, $name')),
        containsSemantics(isButton: true, hasTapAction: true),
      );
    }
    semantics.dispose();
  });

  testWidgets('keys that an old version has saved do not break the page', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'app_shortcut': '',
      'app_shortcut_replace': 'cmd+shift++',
      'app_shortcut_append': 'Meta + Shift + Arrow Down',
    });
    await pumpPage(tester);
    expect(tester.takeException(), isNull);
    expect(shownKeys(tester), hasLength(3));

    await tap(tester, changeCorrection);
    expect(tester.takeException(), isNull);
    await press(tester, [cmd, shift, LogicalKeyboardKey.keyX]);
    await press(tester, [enter]);
    expect(shownKeys(tester).first, '⌘⇧X');
  });

  testWidgets('keys stand from the left to the right in Arabic too', (
    tester,
  ) async {
    await pumpPage(tester, locale: const Locale('ar'));

    expect(
      tester.getCenter(find.text('A')).dx,
      greaterThan(tester.getCenter(find.text('⌘').first).dx),
    );
  });

  for (final (window, font) in const [
    (Size(1180, 720), 14.0),
    (Size(980, 600), 20.0),
    (Size(800, 600), 14.0),
    (Size(800, 600), 20.0),
  ]) {
    testWidgets('has room for long keys at $window with $font in any '
        'language', (tester) async {
      SharedPreferences.setMockInitialValues({
        'app_shortcut': 'cmd+ctrl+alt+shift+space',
        'app_shortcut_replace': 'cmd+ctrl+alt+shift+space',
        'app_shortcut_append': 'cmd+ctrl+alt+shift+space',
      });
      for (final locale in AppLocalizations.supportedLocales) {
        await pumpPage(
          tester,
          window: window,
          menuFontSize: font,
          locale: locale,
        );
        expect(tester.takeException(), isNull, reason: '$locale');
        final keys = tester.getRect(find.byType(AppKeyCaps).first);
        expect(keys.left, greaterThan(0), reason: '$locale');
        for (final button in [changeCorrection, changeReplace, changeAppend]) {
          final box = tester.getRect(button);
          expect(box.right, lessThan(window.width), reason: '$locale');
          expect(box.left, greaterThan(0), reason: '$locale');
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
