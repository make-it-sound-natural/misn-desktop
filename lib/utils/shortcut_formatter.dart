import 'package:flutter/services.dart';

/// Utility class for formatting and validating keyboard shortcuts.
class ShortcutFormatter {
  /// The keys of a saved shortcut with the symbols of macOS: `⌘`, `⇧` and `K`
  /// for `cmd+shift+k`.
  static List<String> keysOf(String shortcut) => [
    for (final part in shortcut.split('+'))
      if (part.isNotEmpty) _symbolOf(part),
  ];

  /// A saved shortcut in one word: `⌘⇧K` for `cmd+shift+k`.
  static String formatShortcutDisplay(String shortcut) =>
      keysOf(shortcut).join();

  static String _symbolOf(String part) => switch (part.toLowerCase().trim()) {
    'enter' => '↵',
    'backspace' => '⌫',
    'arrow left' => '←',
    'arrow right' => '→',
    'arrow up' => '↑',
    'arrow down' => '↓',
    'cmd' || 'command' || 'meta' => '⌘',
    'shift' => '⇧',
    'ctrl' || 'control' => '⌃',
    'alt' || 'option' => '⌥',
    _ => part.toUpperCase(),
  };

  /// Writes a shortcut the way it is saved, for example `cmd+shift+k`: the
  /// modifiers that are [held] down, and the [key] besides them.
  static String shortcutToString(HardwareKeyboard held, String? key) => [
    if (held.isMetaPressed) 'cmd',
    if (held.isControlPressed) 'ctrl',
    if (held.isAltPressed) 'alt',
    if (held.isShiftPressed) 'shift',
    ?key,
  ].join('+');

  /// Whether [key] is ⌘, ⌃, ⌥, or ⇧, on the left or on the right.
  static bool isModifier(LogicalKeyboardKey key) => _modifiers.contains(key);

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
