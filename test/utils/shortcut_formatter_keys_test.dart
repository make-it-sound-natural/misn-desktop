import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';

void main() {
  String? nameOf(LogicalKeyboardKey logical, PhysicalKeyboardKey physical) =>
      ShortcutFormatter.keyName(
        KeyDownEvent(
          physicalKey: physical,
          logicalKey: logical,
          timeStamp: Duration.zero,
        ),
      );

  group('the name of a key', () {
    test('is the letter or the digit on it', () {
      expect(nameOf(LogicalKeyboardKey.keyK, PhysicalKeyboardKey.keyK), 'k');
      expect(
        nameOf(LogicalKeyboardKey.digit7, PhysicalKeyboardKey.digit7),
        '7',
      );
    });

    test('is the letter of the layout, wherever it is', () {
      // M on a French keyboard and Z on a German one.
      expect(
        nameOf(LogicalKeyboardKey.keyM, PhysicalKeyboardKey.semicolon),
        'm',
      );
      expect(nameOf(LogicalKeyboardKey.keyZ, PhysicalKeyboardKey.keyY), 'z');
    });

    test('is the sign without ⇧', () {
      expect(
        nameOf(LogicalKeyboardKey.question, PhysicalKeyboardKey.slash),
        '/',
      );
      expect(
        nameOf(LogicalKeyboardKey.tilde, PhysicalKeyboardKey.backquote),
        '`',
      );
    });

    test('is the sign of a US keyboard in any other layout', () {
      // The key beside the right ⇧ types a full stop in Russian.
      expect(
        nameOf(LogicalKeyboardKey.period, PhysicalKeyboardKey.slash),
        '/',
      );
      expect(
        nameOf(const LogicalKeyboardKey(0xDF), PhysicalKeyboardKey.minus),
        '-',
      );
    });

    test('is a word for a key without a character', () {
      expect(
        nameOf(LogicalKeyboardKey.space, PhysicalKeyboardKey.space),
        'space',
      );
      expect(
        nameOf(LogicalKeyboardKey.enter, PhysicalKeyboardKey.enter),
        'enter',
      );
      expect(nameOf(LogicalKeyboardKey.f5, PhysicalKeyboardKey.f5), 'f5');
      expect(
        nameOf(LogicalKeyboardKey.arrowLeft, PhysicalKeyboardKey.arrowLeft),
        'arrow left',
      );
      expect(
        nameOf(LogicalKeyboardKey.backspace, PhysicalKeyboardKey.backspace),
        'backspace',
      );
    });

    test('is missing for a modifier', () {
      expect(
        nameOf(LogicalKeyboardKey.metaRight, PhysicalKeyboardKey.metaRight),
        isNull,
      );
      expect(
        nameOf(LogicalKeyboardKey.shiftLeft, PhysicalKeyboardKey.shiftLeft),
        isNull,
      );
    });
  });

  test('a key without a character is shown with its sign', () {
    for (final (shortcut, shown) in const [
      ('cmd+enter', '⌘↵'),
      ('cmd+shift+backspace', '⌘⇧⌫'),
      ('ctrl+arrow left', '⌃←'),
      ('ctrl+arrow right', '⌃→'),
      ('ctrl+arrow up', '⌃↑'),
      ('ctrl+arrow down', '⌃↓'),
      ('cmd+f12', '⌘F12'),
    ]) {
      expect(ShortcutFormatter.formatShortcutDisplay(shortcut), shown);
    }
  });

  test('native has a key code for every key that can be recorded', () {
    final source = File('macos/Runner/KeyCodeMapper.swift').readAsStringSync();
    final native = {
      for (final match in RegExp(r'"(.+)": UInt32\(').allMatches(source))
        match[1]!.replaceAll(r'\\', r'\'),
    };

    // Other names for keys that are there already, and Escape, which closes
    // the recorder.
    const others = {'return', 'esc', 'escape', '~'};
    expect(ShortcutFormatter.keyNames, native.difference(others));
  });
}
