import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';
import 'package:make_it_sound_natural/widgets/shortcut_recording.dart';

import '../services/native_side_stub.dart';

void main() {
  const cmd = LogicalKeyboardKey.metaLeft;
  const shift = LogicalKeyboardKey.shiftLeft;
  const keyJ = LogicalKeyboardKey.keyJ;
  const keyK = LogicalKeyboardKey.keyK;

  late ShortcutRecording recording;

  /// Every key that the test presses goes to the recording.
  void start() {
    recording = ShortcutRecording()
      ..keyNames = {
        for (final MapEntry(:key, :value) in usKeyNames.entries)
          kMacOsToPhysicalKey[key]!: value,
      };
    bool take(KeyEvent event) {
      recording.onKey(event);
      return true;
    }

    HardwareKeyboard.instance.addHandler(take);
    addTearDown(() {
      HardwareKeyboard.instance.removeHandler(take);
      recording.dispose();
    });
  }

  Future<void> hold(WidgetTester tester, LogicalKeyboardKey key) =>
      tester.sendKeyDownEvent(key, platform: 'macos');

  Future<void> release(WidgetTester tester, LogicalKeyboardKey key) =>
      tester.sendKeyUpEvent(key, platform: 'macos');

  Future<void> press(
    WidgetTester tester,
    List<LogicalKeyboardKey> keys,
  ) async {
    for (final key in keys) {
      await hold(tester, key);
    }
    for (final key in keys.reversed) {
      await release(tester, key);
    }
  }

  testWidgets('grows with every key and ends with the last release', (
    tester,
  ) async {
    start();
    expect(recording.state, ShortcutRecordingState.idle);
    expect(recording.shortcut, isEmpty);

    await hold(tester, cmd);
    expect(recording.state, ShortcutRecordingState.recording);
    expect(recording.shortcut, 'cmd');
    await hold(tester, shift);
    expect(recording.shortcut, 'cmd+shift');
    await hold(tester, keyJ);
    expect(recording.shortcut, 'cmd+shift+j');

    await release(tester, cmd);
    await release(tester, keyJ);
    expect(recording.state, ShortcutRecordingState.recording);
    expect(recording.shortcut, 'cmd+shift+j');
    await release(tester, shift);
    expect(recording.state, ShortcutRecordingState.valid);
    expect(recording.shortcut, 'cmd+shift+j');
  });

  testWidgets('modifiers come first, however the keys were pressed', (
    tester,
  ) async {
    start();
    await press(tester, [
      keyJ,
      shift,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.controlLeft,
      cmd,
    ]);

    expect(recording.shortcut, 'cmd+ctrl+alt+shift+j');
    expect(recording.state, ShortcutRecordingState.valid);
  });

  testWidgets('a modifier counts once, also with both of its keys', (
    tester,
  ) async {
    start();
    await press(tester, [cmd, LogicalKeyboardKey.metaRight, keyJ]);

    expect(recording.shortcut, 'cmd+j');
  });

  testWidgets('a second letter takes the place of the first one', (
    tester,
  ) async {
    start();
    await press(tester, [cmd, keyJ, keyK]);

    expect(recording.shortcut, 'cmd+k');
  });

  testWidgets('keys without ⌘ or ⌃, or without another key, are invalid', (
    tester,
  ) async {
    start();
    await press(tester, [shift, keyJ]);
    expect(recording.state, ShortcutRecordingState.invalid);
    expect(recording.shortcut, 'shift+j');

    await press(tester, [cmd, shift]);
    expect(recording.state, ShortcutRecordingState.invalid);
    expect(recording.shortcut, 'cmd+shift');
  });

  testWidgets('function keys, arrows, ⌫, and Tab can belong to a shortcut', (
    tester,
  ) async {
    start();
    for (final (key, name) in const [
      (LogicalKeyboardKey.f1, 'f1'),
      (LogicalKeyboardKey.f12, 'f12'),
      (LogicalKeyboardKey.arrowLeft, 'arrow left'),
      (LogicalKeyboardKey.arrowRight, 'arrow right'),
      (LogicalKeyboardKey.arrowUp, 'arrow up'),
      (LogicalKeyboardKey.arrowDown, 'arrow down'),
      (LogicalKeyboardKey.backspace, 'backspace'),
      (LogicalKeyboardKey.tab, 'tab'),
    ]) {
      await press(tester, [cmd, shift, key]);
      expect(recording.shortcut, 'cmd+shift+$name');
      expect(recording.state, ShortcutRecordingState.valid, reason: name);
    }
  });

  testWidgets('a key that native cannot register is refused at once', (
    tester,
  ) async {
    start();
    for (final key in const [
      LogicalKeyboardKey.numpad1,
      LogicalKeyboardKey.numpadEnter,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.pageUp,
      LogicalKeyboardKey.delete,
      LogicalKeyboardKey.f13,
      LogicalKeyboardKey.audioVolumeUp,
    ]) {
      await press(tester, [cmd, key]);
      expect(
        recording.state,
        ShortcutRecordingState.refused,
        reason: key.keyLabel,
      );
      expect(recording.takenBy, isNull);
    }

    // Without ⌘ or ⌃ that is what is missing first.
    await press(tester, [shift, LogicalKeyboardKey.home]);
    expect(recording.state, ShortcutRecordingState.invalid);
  });

  testWidgets('a key has the name that native gives it, and no other', (
    tester,
  ) async {
    Future<void> pressWithCommand(
      LogicalKeyboardKey types,
      PhysicalKeyboardKey place,
    ) async {
      await hold(tester, cmd);
      await tester.sendKeyDownEvent(
        types,
        physicalKey: place,
        platform: 'macos',
      );
      await tester.sendKeyUpEvent(types, physicalKey: place, platform: 'macos');
      await release(tester, cmd);
    }

    start();
    recording.keyNames = {
      PhysicalKeyboardKey.keyS: 's',
      PhysicalKeyboardKey.comma: ',',
    };

    // It types O, and S together with ⌘.
    await pressWithCommand(LogicalKeyboardKey.keyO, PhysicalKeyboardKey.keyS);
    expect(recording.shortcut, 'cmd+s');
    expect(recording.state, ShortcutRecordingState.valid);

    // On a French keyboard the comma lies elsewhere, and native would take the
    // key at its place in the US.
    await pressWithCommand(LogicalKeyboardKey.comma, PhysicalKeyboardKey.keyM);
    expect(recording.shortcut, 'cmd+,');
    expect(recording.state, ShortcutRecordingState.refused);
    expect(recording.takenBy, isNull);
  });

  testWidgets('new keys replace what was recorded before', (tester) async {
    start();
    await press(tester, [cmd, keyJ]);
    recording.refuse(takenBy: ShortcutOwner.paste);
    expect(recording.state, ShortcutRecordingState.refused);
    expect(recording.takenBy, ShortcutOwner.paste);
    expect(recording.shortcut, 'cmd+j');

    await hold(tester, cmd);
    expect(recording.state, ShortcutRecordingState.recording);
    expect(recording.shortcut, 'cmd');
    expect(recording.takenBy, isNull);
    await hold(tester, keyK);
    await release(tester, keyK);
    await release(tester, cmd);
    expect(recording.shortcut, 'cmd+k');
    expect(recording.state, ShortcutRecordingState.valid);
  });

  testWidgets('an abandoned recording goes back to the one before', (
    tester,
  ) async {
    start();
    await press(tester, [cmd, keyJ]);
    recording.refuse(takenBy: ShortcutOwner.paste);

    await hold(tester, shift);
    recording.abandon();
    expect(recording.state, ShortcutRecordingState.refused);
    expect(recording.shortcut, 'cmd+j');
    expect(recording.takenBy, ShortcutOwner.paste);

    // The key comes up later, and that means nothing any more.
    await release(tester, shift);
    expect(recording.state, ShortcutRecordingState.refused);
  });

  testWidgets('a release that never came does not block the next keys', (
    tester,
  ) async {
    start();
    await hold(tester, cmd);
    await hold(tester, keyJ);
    recording.abandon();
    expect(recording.state, ShortcutRecordingState.idle);
    await release(tester, keyJ);
    await release(tester, cmd);

    await press(tester, [cmd, keyK]);
    expect(recording.shortcut, 'cmd+k');
    expect(recording.state, ShortcutRecordingState.valid);
  });

  testWidgets('nothing changes the keys while they are checked', (
    tester,
  ) async {
    start();
    await press(tester, [cmd, keyJ]);
    recording.validate();

    await press(tester, [cmd, keyK]);
    recording.abandon();
    expect(recording.state, ShortcutRecordingState.validating);
    expect(recording.shortcut, 'cmd+j');
  });

  testWidgets('clear forgets the keys', (tester) async {
    start();
    await press(tester, [cmd, keyJ]);
    recording.clear();

    expect(recording.state, ShortcutRecordingState.idle);
    expect(recording.shortcut, isEmpty);
  });
}
