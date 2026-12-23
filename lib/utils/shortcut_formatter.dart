import 'dart:io';

import 'package:flutter/services.dart';

/// Utility class for formatting and validating keyboard shortcuts.
class ShortcutFormatter {
  /// Formats a shortcut string for display with platform-specific symbols.
  ///
  /// Converts modifier keys (cmd, ctrl, shift, alt) to their platform-specific
  /// symbols (⌘, ⇧, ⌃, ⌥ on macOS) or text labels on other platforms.
  static String formatShortcutDisplay(String shortcut) {
    if (shortcut.isEmpty) return '';

    final parts = shortcut.split('+');
    final formattedParts = parts.map((part) {
      final lowerPart = part.toLowerCase().trim();
      switch (lowerPart) {
        case 'enter':
          return '↵';
        case 'cmd':
        case 'command':
        case 'meta':
          return Platform.isMacOS ? '⌘' : 'Win';
        case 'shift':
          return Platform.isMacOS ? '⇧' : 'Shift';
        case 'ctrl':
        case 'control':
          return Platform.isMacOS ? '⌃' : 'Ctrl';
        case 'alt':
        case 'option':
          return Platform.isMacOS ? '⌥' : 'Alt';
        default:
          return part.toUpperCase();
      }
    }).toList();

    return formattedParts.join(Platform.isMacOS ? '' : ' + ');
  }

  /// Writes a shortcut the way it is saved, for example `cmd+shift+k`: the
  /// modifiers that are [held] down, and the [key] besides them.
  static String shortcutToString(HardwareKeyboard held, String? key) => [
    if (held.isMetaPressed) 'cmd',
    if (held.isControlPressed) 'ctrl',
    if (held.isAltPressed) 'alt',
    if (held.isShiftPressed) 'shift',
    ?key,
  ].join('+');

  /// The name that the key of [event] has in a saved shortcut, or null for a
  /// modifier.
  ///
  /// Native finds a sign by its place on a US keyboard. With ⇧ or in another
  /// layout the same key types another character, so the place counts here too.
  static String? keyName(KeyEvent event) {
    final key = event.logicalKey;
    if (_modifiers.contains(key)) return null;
    final label = key.keyLabel.toLowerCase();
    if (_letterOrDigit.hasMatch(label)) return label;
    return _namesByPlace[event.physicalKey] ?? label;
  }

  static final RegExp _letterOrDigit = RegExp(r'^[a-z0-9]$');

  static final Set<LogicalKeyboardKey> _modifiers = {
    LogicalKeyboardKey.metaLeft,
    LogicalKeyboardKey.metaRight,
    LogicalKeyboardKey.controlLeft,
    LogicalKeyboardKey.controlRight,
    LogicalKeyboardKey.altLeft,
    LogicalKeyboardKey.altRight,
    LogicalKeyboardKey.shiftLeft,
    LogicalKeyboardKey.shiftRight,
  };

  static final Map<PhysicalKeyboardKey, String> _namesByPlace = {
    PhysicalKeyboardKey.space: 'space',
    PhysicalKeyboardKey.backquote: '`',
    PhysicalKeyboardKey.minus: '-',
    PhysicalKeyboardKey.equal: '=',
    PhysicalKeyboardKey.bracketLeft: '[',
    PhysicalKeyboardKey.bracketRight: ']',
    PhysicalKeyboardKey.backslash: r'\',
    PhysicalKeyboardKey.semicolon: ';',
    PhysicalKeyboardKey.quote: "'",
    PhysicalKeyboardKey.comma: ',',
    PhysicalKeyboardKey.period: '.',
    PhysicalKeyboardKey.slash: '/',
  };

  /// Validates that a shortcut has a command modifier and a real key.
  ///
  /// Checks the parts rather than the joined string: a substring test lets
  /// `cmd+ctrl+shift` pass, which is a chord no key can complete.
  static bool validateShortcutStructure(String shortcut) {
    final parts = shortcut
        .toLowerCase()
        .split('+')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();

    const commandModifiers = {'cmd', 'ctrl', 'meta'};
    const modifiers = {...commandModifiers, 'shift', 'alt', 'opt', 'option'};

    final hasCommandModifier = parts.any(commandModifiers.contains);
    final hasKey = parts.any((part) => !modifiers.contains(part));
    return hasCommandModifier && hasKey;
  }
}
