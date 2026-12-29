import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_panel.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/shortcut_change_dialog.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recorder_caps.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recorder_stage.dart';

import '../press_key.dart';
import '../services/native_side_stub.dart';
import 'dialog_harness.dart';

void main() {
  const cmd = LogicalKeyboardKey.metaLeft;
  const ctrl = LogicalKeyboardKey.controlLeft;
  const alt = LogicalKeyboardKey.altLeft;
  const shift = LogicalKeyboardKey.shiftLeft;
  const keyJ = LogicalKeyboardKey.keyJ;

  final l10n = lookupAppLocalizations(const Locale('en'));
  final dialog = find.byType(ShortcutChangeDialog);
  final stage = find.byType(ShortcutRecorderStage);
  final save = find.widgetWithText(FilledButton, 'Save');
  final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
  final clear = find.widgetWithText(TextButton, 'Clear');

  late NativeSideStub native;

  /// What every closed dialog has answered.
  late List<String?> answers;

  setUp(() {
    native = NativeSideStub();
    native.answers[MethodChannelMethods.validateShortcut] = () => {
      'isValid': true,
    };
    answers = [];
  });

  Future<void> open(
    WidgetTester tester, {
    String current = 'cmd+shift+k',
    String name = 'Correction',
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
      onOpen: (context) async => answers.add(
        await showAppDialog<String>(
          context: context,
          barrierDismissible: false,
          builder: (_) =>
              ShortcutChangeDialog(name: name, currentShortcut: current),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> hold(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final key in keys) {
      expect(await tester.sendKeyDownEvent(key, platform: 'macos'), isTrue);
    }
    // The wave goes on as long as keys are held.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> release(
    WidgetTester tester,
    List<LogicalKeyboardKey> keys,
  ) async {
    for (final key in keys) {
      await tester.sendKeyUpEvent(key, platform: 'macos');
    }
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    await hold(tester, keys);
    await release(tester, keys);
  }

  /// What stands on the caps, from the left to the right.
  List<String> capsOf(WidgetTester tester) => [
    for (final text in tester.widgetList<Text>(
      find.descendant(
        of: find.byType(ShortcutRecorderCaps),
        matching: find.byType(Text),
      ),
    ))
      text.data!,
  ];

  Finder inStage(String words) =>
      find.descendant(of: stage, matching: find.text(words));

  bool isOn(WidgetTester tester, Finder button) =>
      tester.widget<ButtonStyleButton>(button).enabled;

  bool hasFocus(WidgetTester tester, Finder button) => Focus.of(
    tester.element(
      find.descendant(
        of: button,
        matching: find.byType(Text),
      ),
    ),
  ).hasPrimaryFocus;

  group('recording', () {
    testWidgets('shows the keys while they are held, and words below', (
      tester,
    ) async {
      await open(tester);
      expect(inStage(l10n.pressKeyCombination), findsOneWidget);
      expect(capsOf(tester), isEmpty);
      expect(isOn(tester, save), isFalse);
      expect(clear, findsNothing);

      await hold(tester, [cmd]);
      expect(capsOf(tester), ['⌘']);
      expect(inStage(l10n.shortcutReleaseKeys), findsOneWidget);
      await hold(tester, [shift, keyJ]);
      expect(capsOf(tester), ['⌘', '⇧', 'J']);
      expect(isOn(tester, save), isFalse);

      await release(tester, [keyJ, shift, cmd]);
      expect(capsOf(tester), ['⌘', '⇧', 'J']);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
      expect(isOn(tester, save), isTrue);
      expect(clear, findsOneWidget);
    });

    testWidgets('a key appears in the frame after it was pressed', (
      tester,
    ) async {
      await open(tester);
      await tester.sendKeyDownEvent(cmd, platform: 'macos');
      await tester.sendKeyDownEvent(keyJ, platform: 'macos');
      await tester.pump();

      expect(capsOf(tester), ['⌘', 'J']);
      await release(tester, [keyJ, cmd]);
    });

    testWidgets('a key that comes later takes its place among the others', (
      tester,
    ) async {
      await open(tester);
      await hold(tester, [keyJ, shift]);
      expect(capsOf(tester), ['⇧', 'J']);
      await hold(tester, [cmd]);
      expect(capsOf(tester), ['⌘', '⇧', 'J']);

      await release(tester, [cmd, shift, keyJ]);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
    });

    testWidgets('says that ⌘ or ⌃ is missing', (tester) async {
      await open(tester);
      await press(tester, [shift, keyJ]);

      expect(inStage(l10n.shortcutMustIncludeModifier), findsOneWidget);
      expect(isOn(tester, save), isFalse);
      expect(clear, findsOneWidget);

      // The next keys are better.
      await press(tester, [ctrl, keyJ]);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
      expect(capsOf(tester), ['⌃', 'J']);
    });

    testWidgets('says at once that a key cannot be used', (tester) async {
      await open(tester);
      await press(tester, [cmd, LogicalKeyboardKey.home]);

      expect(inStage(l10n.shortcutInvalid), findsOneWidget);
      expect(isOn(tester, save), isFalse);
      expect(clear, findsOneWidget);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);
      expect(
        native.argumentsOf(MethodChannelMethods.validateShortcut),
        isEmpty,
      );
    });

    testWidgets('shows a sign and the space bar as they are on the keys', (
      tester,
    ) async {
      await open(tester);
      await hold(tester, [cmd, shift]);
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.question,
        physicalKey: PhysicalKeyboardKey.slash,
        platform: 'macos',
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(capsOf(tester), ['⌘', '⇧', '/']);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.question,
        physicalKey: PhysicalKeyboardKey.slash,
        platform: 'macos',
      );
      await release(tester, [shift, cmd]);

      await press(tester, [cmd, LogicalKeyboardKey.space]);
      expect(capsOf(tester), ['⌘', 'SPACE']);
    });

    testWidgets('asks for the names of the keys before every recording', (
      tester,
    ) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);
      expect(capsOf(tester), ['⌘', 'J']);

      // The user takes another keyboard in the menu bar.
      native.answers[MethodChannelMethods.getKeyNames] = () => {0x26: 'h'};
      await press(tester, [cmd, keyJ]);
      expect(capsOf(tester), ['⌘', 'H']);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
    });

    testWidgets('names a key as native does now, not as it did when the key '
        'went down', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);

      // Native answers while the first key of the recording is held already.
      native.answers[MethodChannelMethods.getKeyNames] = () => {0x26: 'h'};
      await hold(tester, [keyJ]);
      await hold(tester, [cmd]);
      await release(tester, [cmd, keyJ]);
      expect(capsOf(tester), ['⌘', 'H']);

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(answers, ['cmd+h']);
    });

    testWidgets('shows the sign of a key without a character', (tester) async {
      await open(tester);
      await press(tester, [cmd, shift, LogicalKeyboardKey.arrowLeft]);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
      expect(capsOf(tester), ['⌘', '⇧', '←']);

      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(answers, ['cmd+shift+arrow left']);
    });

    testWidgets('no key goes further than the recorder', (tester) async {
      await open(tester);

      for (final key in [
        LogicalKeyboardKey.keyQ,
        LogicalKeyboardKey.keyW,
        LogicalKeyboardKey.arrowDown,
        LogicalKeyboardKey.enter,
      ]) {
        // `hold` expects that the key is taken.
        await press(tester, [cmd, key]);
        expect(dialog, findsOneWidget);
      }
      await press(tester, [LogicalKeyboardKey.space]);
      await press(tester, [LogicalKeyboardKey.enter]);
      expect(dialog, findsOneWidget);
      expect(answers, isEmpty);
    });

    testWidgets('clear begins again', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tap(clear);
      await tester.pumpAndSettle();

      expect(capsOf(tester), isEmpty);
      expect(inStage(l10n.pressKeyCombination), findsOneWidget);
      expect(clear, findsNothing);
      expect(isOn(tester, save), isFalse);

      await press(tester, [ctrl, keyJ]);
      expect(capsOf(tester), ['⌃', 'J']);
    });

    testWidgets('forgets half a shortcut when the app is left', (
      tester,
    ) async {
      await open(tester);
      await hold(tester, [cmd]);
      expect(capsOf(tester), ['⌘']);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(capsOf(tester), isEmpty);
      expect(inStage(l10n.pressKeyCombination), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await release(tester, [cmd]);
      expect(inStage(l10n.pressKeyCombination), findsOneWidget);
    });
  });

  group('saving', () {
    testWidgets('Enter asks native and closes with the shortcut', (
      tester,
    ) async {
      await open(tester);
      await press(tester, [cmd, alt, shift, keyJ]);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);

      expect(native.argumentsOf(MethodChannelMethods.validateShortcut), [
        'cmd+alt+shift+j',
      ]);
      expect(answers, ['cmd+alt+shift+j']);
      expect(dialog, findsNothing);
    });

    testWidgets('the button does the same', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(answers, ['cmd+j']);
    });

    testWidgets('the shortcut of today is not taken by itself', (
      tester,
    ) async {
      await open(tester, current: 'cmd+shift+j');
      await press(tester, [cmd, shift, keyJ]);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);

      expect(
        native.argumentsOf(MethodChannelMethods.validateShortcut),
        isEmpty,
      );
      expect(answers, ['cmd+shift+j']);
    });

    testWidgets('says what has the keys already', (tester) async {
      native.answers[MethodChannelMethods.validateShortcut] = () => {
        'isValid': false,
        'takenBy': ShortcutOwner.replaceContext.name,
      };
      await open(tester, locale: const Locale('de'));
      await press(tester, [cmd, shift, keyJ]);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);

      expect(inStage('Konflikt mit „Kontext ersetzen“'), findsOneWidget);
      expect(capsOf(tester), ['⌘', '⇧', 'J']);
      expect(isOn(tester, find.byType(FilledButton)), isFalse);
      expect(answers, isEmpty);

      // Other keys may be free.
      native.answers[MethodChannelMethods.validateShortcut] = () => {
        'isValid': true,
      };
      await press(tester, [ctrl, keyJ]);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);
      expect(answers, ['ctrl+j']);
    });

    for (final (what, answer) in <(String, Object? Function())>[
      (
        'a key that native does not know',
        () => {'isValid': false, 'takenBy': null},
      ),
      ('an answer without a name', () => {'isValid': false}),
      ('no answer', () => null),
      ('an error', () => throw PlatformException(code: 'BROKEN')),
    ]) {
      testWidgets('$what is only an invalid shortcut', (tester) async {
        native.answers[MethodChannelMethods.validateShortcut] = answer;
        await open(tester);
        await press(tester, [cmd, LogicalKeyboardKey.f5]);
        await pressAndSettle(tester, LogicalKeyboardKey.enter);

        expect(inStage(l10n.shortcutInvalid), findsOneWidget);
        expect(find.textContaining('Conflicts'), findsNothing);
        expect(dialog, findsOneWidget);
      });
    }

    testWidgets('asks only once, however often Save is pressed', (
      tester,
    ) async {
      final answer = Completer<Object?>();
      native.answers[MethodChannelMethods.validateShortcut] = () =>
          answer.future;
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tap(save);
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 300));
      expect(inStage(l10n.validatingShortcut), findsOneWidget);
      expect(capsOf(tester), ['⌘', 'J']);
      expect(isOn(tester, save), isFalse);
      expect(clear, findsNothing);

      // Keys do nothing while it waits.
      await hold(tester, [cmd, LogicalKeyboardKey.keyL]);
      await tester.sendKeyUpEvent(
        LogicalKeyboardKey.keyL,
        platform: 'macos',
      );
      await tester.sendKeyUpEvent(cmd, platform: 'macos');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      expect(capsOf(tester), ['⌘', 'J']);

      answer.complete({'isValid': true});
      await tester.pumpAndSettle();
      expect(
        native.argumentsOf(MethodChannelMethods.validateShortcut),
        hasLength(1),
      );
      expect(answers, ['cmd+j']);
    });
  });

  group('the buttons', () {
    testWidgets('Tab reaches them, and Enter presses them', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);

      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, clear), isTrue);
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, cancel), isTrue);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);

      expect(answers, [null]);
      expect(
        native.argumentsOf(MethodChannelMethods.validateShortcut),
        isEmpty,
      );
    });

    testWidgets('⇧Tab goes back and records nothing', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);

      // ⇧ looks like the first key of a shortcut until Tab follows.
      await hold(tester, [shift]);
      expect(capsOf(tester), ['⇧']);
      expect(isOn(tester, save), isFalse);
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, save), isTrue);
      expect(capsOf(tester), ['⌘', 'J']);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);

      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, cancel), isTrue);
      await release(tester, [shift]);
      await tester.sendKeyDownEvent(shift, platform: 'macos');
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      await release(tester, [shift]);
      expect(hasFocus(tester, clear), isTrue);
      expect(capsOf(tester), ['⌘', 'J']);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
    });

    testWidgets('Tab can belong to a shortcut, whatever is released first', (
      tester,
    ) async {
      const tab = LogicalKeyboardKey.tab;
      await open(tester);

      for (final released in [
        [ctrl, tab],
        [tab, ctrl],
      ]) {
        await hold(tester, [ctrl, tab]);
        await release(tester, released);
        expect(capsOf(tester), ['⌃', 'TAB']);
        expect(inStage(l10n.shortcutRecorded), findsOneWidget);
        expect(hasFocus(tester, clear), isFalse);
      }
    });

    testWidgets('the next keys may come before Tab is released', (
      tester,
    ) async {
      const tab = LogicalKeyboardKey.tab;
      await open(tester);
      await tester.sendKeyDownEvent(tab, platform: 'macos');
      await tester.pumpAndSettle();
      expect(hasFocus(tester, cancel), isTrue);

      await hold(tester, [keyJ]);
      await tester.sendKeyUpEvent(tab, platform: 'macos');
      await hold(tester, [cmd]);
      await release(tester, [keyJ, cmd]);
      expect(capsOf(tester), ['⌘', 'J']);
      expect(inStage(l10n.shortcutRecorded), findsOneWidget);
    });

    testWidgets('Space presses them too', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      await pressAndSettle(tester, LogicalKeyboardKey.space);

      expect(inStage(l10n.pressKeyCombination), findsOneWidget);
      expect(capsOf(tester), isEmpty);

      // The button is gone, and the keys are recorded again.
      await press(tester, [ctrl, LogicalKeyboardKey.space]);
      expect(capsOf(tester), ['⌃', 'SPACE']);
    });

    testWidgets('new keys take the focus from a button, so Enter saves', (
      tester,
    ) async {
      await open(tester);
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      expect(hasFocus(tester, cancel), isTrue);

      await press(tester, [cmd, keyJ]);
      expect(hasFocus(tester, cancel), isFalse);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);
      expect(answers, ['cmd+j']);
    });

    testWidgets('an Enter that is held after opening does nothing', (
      tester,
    ) async {
      await open(tester);
      await pressAndSettle(tester, LogicalKeyboardKey.escape);
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      await tester.sendKeyDownEvent(
        LogicalKeyboardKey.enter,
        platform: 'macos',
      );
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);
      for (var i = 0; i < 5; i++) {
        await tester.sendKeyRepeatEvent(
          LogicalKeyboardKey.enter,
          platform: 'macos',
        );
        await tester.pumpAndSettle();
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter, platform: 'macos');
      await tester.pumpAndSettle();

      expect(dialog, findsOneWidget);
      expect(inStage(l10n.pressKeyCombination), findsOneWidget);
    });
  });

  group('closing', () {
    testWidgets('Escape cancels, also while keys are held', (tester) async {
      await open(tester);
      await hold(tester, [cmd]);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape, platform: 'macos');
      await release(tester, [cmd]);

      expect(dialog, findsNothing);
      expect(answers, [null]);
    });

    testWidgets('an answer that comes later closes nothing else', (
      tester,
    ) async {
      final answer = Completer<Object?>();
      native.answers[MethodChannelMethods.validateShortcut] = () =>
          answer.future;
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tap(save);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape, platform: 'macos');

      // It comes while the dialog is still fading.
      answer.complete({'isValid': true});
      await tester.pumpAndSettle();
      expect(answers, [null]);
      expect(dialog, findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('doing it twice closes only the dialog', (tester) async {
      await open(tester);
      await tester.tap(cancel);
      await tester.tap(cancel, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(answers, [null]);

      await open(tester, current: 'cmd+j');
      await press(tester, [cmd, keyJ]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      await tester.pumpAndSettle();
      expect(answers, [null, 'cmd+j']);

      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tap(save);
      await tester.tap(save, warnIfMissed: false);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      await tester.pumpAndSettle();
      expect(answers, [null, 'cmd+j', 'cmd+j']);

      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a click beside it does not close it', (tester) async {
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();

      expect(capsOf(tester), ['⌘', 'J']);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);
      expect(answers, ['cmd+j']);
    });

    testWidgets('the page may go away while native is asked', (tester) async {
      final answer = Completer<Object?>();
      native.answers[MethodChannelMethods.validateShortcut] = () =>
          answer.future;
      await open(tester);
      await press(tester, [cmd, keyJ]);
      await tester.tap(save);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      answer.complete({'isValid': true});
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(native.calls.last.method, MethodChannelMethods.enableShortcuts);
    });
  });

  group('the shortcuts of the app', () {
    List<String> switches() => [
      for (final call in native.calls)
        if (call.method == MethodChannelMethods.disableShortcuts ||
            call.method == MethodChannelMethods.enableShortcuts)
          call.method,
    ];

    testWidgets('are off as long as the dialog is there', (tester) async {
      await open(tester);
      expect(switches(), [MethodChannelMethods.disableShortcuts]);
      await press(tester, [cmd, keyJ]);
      expect(switches(), [MethodChannelMethods.disableShortcuts]);

      await pressAndSettle(tester, LogicalKeyboardKey.escape);
      expect(switches(), [
        MethodChannelMethods.disableShortcuts,
        MethodChannelMethods.enableShortcuts,
      ]);
    });

    testWidgets('stay off when it is opened again at once', (tester) async {
      await open(tester);
      await pressAndSettle(tester, LogicalKeyboardKey.escape);
      await pressAndSettle(tester, LogicalKeyboardKey.tab);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);
      expect(dialog, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape, platform: 'macos');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));
      // The last dialog is still fading.
      expect(dialog, findsOneWidget);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);

      expect(dialog, findsOneWidget);
      expect(switches().last, MethodChannelMethods.disableShortcuts);
      await pressAndSettle(tester, LogicalKeyboardKey.escape);
      expect(dialog, findsNothing);
      expect(switches().last, MethodChannelMethods.enableShortcuts);
    });

    testWidgets('work in other apps although the dialog is still open', (
      tester,
    ) async {
      await open(tester);
      // The user hides the window and brings it back later.
      for (final (state, expected) in const [
        (AppLifecycleState.resumed, <String>[]),
        (AppLifecycleState.inactive, [MethodChannelMethods.enableShortcuts]),
        (AppLifecycleState.hidden, <String>[]),
        (AppLifecycleState.inactive, <String>[]),
        (AppLifecycleState.resumed, [MethodChannelMethods.disableShortcuts]),
      ]) {
        native.calls.clear();
        tester.binding.handleAppLifecycleStateChanged(state);
        expect(switches(), expected, reason: '$state');
      }

      await press(tester, [cmd, keyJ]);
      await pressAndSettle(tester, LogicalKeyboardKey.enter);
      expect(answers, ['cmd+j']);
      expect(switches().last, MethodChannelMethods.enableShortcuts);
    });

    testWidgets('stay on when it opens while another app is in front', (
      tester,
    ) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await open(tester);
      expect(switches(), isEmpty);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(switches(), [MethodChannelMethods.disableShortcuts]);
    });

    for (final isHidden in [false, true]) {
      testWidgets('stay on when it closes while another app is in front'
          '${isHidden ? ' and the window is hidden' : ''}', (tester) async {
        final answer = Completer<Object?>();
        native.answers[MethodChannelMethods.validateShortcut] = () =>
            answer.future;
        await open(tester);
        await press(tester, [cmd, keyJ]);
        await tester.tap(save);
        native.calls.clear();
        [
          AppLifecycleState.inactive,
          if (isHidden) AppLifecycleState.hidden,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        answer.complete({'isValid': true});
        await tester.pumpAndSettle();
        expect(answers, ['cmd+j']);
        expect(switches(), [MethodChannelMethods.enableShortcuts]);

        [
          if (isHidden) AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ].forEach(tester.binding.handleAppLifecycleStateChanged);
        await tester.pumpAndSettle();
        expect(dialog, findsNothing);
        expect(switches().last, MethodChannelMethods.enableShortcuts);
      });
    }
  });

  group('the look', () {
    testWidgets('names the shortcut and its keys of today', (tester) async {
      await open(tester, name: 'Replace Context', current: 'cmd+shift+l');

      expect(find.text('Change Keyboard Shortcut'), findsOneWidget);
      final semantics = tester.ensureSemantics();
      expect(
        find.bySemanticsLabel(RegExp('Replace Context, now ⌘⇧L')),
        findsOneWidget,
      );
      semantics.dispose();
    });

    testWidgets('rests when no key is held', (tester) async {
      await open(tester);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await hold(tester, [cmd, keyJ]);
      expect(tester.binding.hasScheduledFrame, isTrue);
      await release(tester, [keyJ, cmd]);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });

    testWidgets('is at its end at once with reduced motion', (tester) async {
      native.answers[MethodChannelMethods.validateShortcut] = () => {
        'isValid': false,
      };
      await open(tester, reducesMotion: true);
      await tester.sendKeyDownEvent(cmd, platform: 'macos');
      await tester.sendKeyDownEvent(keyJ, platform: 'macos');
      await tester.pump();
      expect(capsOf(tester), ['⌘', 'J']);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.sendKeyUpEvent(keyJ, platform: 'macos');
      await tester.sendKeyUpEvent(cmd, platform: 'macos');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
      await tester.pump();
      await tester.pump();
      expect(inStage(l10n.shortcutInvalid), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse);

      await tester.tap(clear);
      await tester.pump();
      expect(capsOf(tester), isEmpty);
    });

    testWidgets('screen readers hear the keys and how it goes on', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      List<String> said() => [
        for (final it in tester.takeAnnouncements())
          it.assertiveness == Assertiveness.assertive
              ? '${it.message}!'
              : it.message,
      ];
      await open(tester);
      expect(said(), isEmpty);
      await press(tester, [keyJ]);
      expect(said(), [
        l10n.shortcutReleaseKeys,
        '${l10n.shortcutMustIncludeModifier}!',
      ]);
      await press(tester, [cmd, shift, keyJ]);
      expect(said(), [l10n.shortcutReleaseKeys, l10n.shortcutRecorded]);

      final node = tester.getSemantics(stage);
      expect(node.label, l10n.newShortcut);
      expect(node.value, '⌘⇧J');
      expect(
        tester.getSemantics(inStage(l10n.shortcutRecorded)),
        containsSemantics(label: l10n.shortcutRecorded, isLiveRegion: true),
      );
      semantics.dispose();
    });

    testWidgets('a long row of keys fits into the stage', (tester) async {
      await open(tester);
      await press(tester, [
        cmd,
        ctrl,
        alt,
        shift,
        LogicalKeyboardKey.audioVolumeDown,
      ]);

      expect(capsOf(tester), ['⌘', '⌃', '⌥', '⇧', 'AUDIO VOLUME DOWN']);
      final room = tester.getRect(stage);
      final last = tester.getRect(inStage('AUDIO VOLUME DOWN'));
      expect(tester.getRect(inStage('⌘')).left, greaterThan(room.left));
      expect(last.right, lessThan(room.right));
      expect(last.height, lessThan(24));
    });

    for (final (window, font) in const [
      (Size(1180, 720), 14.0),
      (Size(980, 600), 20.0),
      (Size(800, 600), 14.0),
      (Size(800, 600), 20.0),
    ]) {
      testWidgets(
        'nothing moves between the states at $window with $font in any '
        'language',
        (tester) async {
          for (final locale in AppLocalizations.supportedLocales) {
            native.answers[MethodChannelMethods.validateShortcut] = () => {
              'isValid': false,
              'takenBy': ShortcutOwner.appendContext.name,
            };
            await open(
              tester,
              window: window,
              menuFontSize: font,
              locale: locale,
              name: lookupAppLocalizations(locale).shortcutReplaceContext,
            );
            final panel = tester.getRect(find.byType(AppDialogPanel));
            final place = tester.getRect(stage);
            void expectSamePlace() {
              expect(tester.takeException(), isNull, reason: '$locale');
              expect(
                tester.getRect(find.byType(AppDialogPanel)),
                panel,
                reason: '$locale',
              );
              expect(tester.getRect(stage), place, reason: '$locale');
            }

            await hold(tester, [cmd, keyJ]);
            expectSamePlace();
            await release(tester, [keyJ, cmd]);
            expectSamePlace();
            await pressAndSettle(tester, LogicalKeyboardKey.enter);
            expect(find.byType(TextButton), findsWidgets);
            expectSamePlace();
            await press(tester, [keyJ]);
            expectSamePlace();
            await pressAndSettle(tester, LogicalKeyboardKey.escape);
            expect(dialog, findsNothing);
          }
        },
      );
    }
  });
}
