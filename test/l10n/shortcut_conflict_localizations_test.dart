import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/shortcut_conflict_localizations.dart';

void main() {
  test('names a taken shortcut in the language of the app', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));

    expect(l10n.shortcutConflictName('Correction Shortcut'), 'Исправление');
    expect(l10n.shortcutConflictName('Copy'), 'Скопировать');
    expect(l10n.shortcutConflictName('Close Window'), 'Закрыть окно');
  });

  test('shows a name that it does not know as it came', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));

    expect(l10n.shortcutConflictName('Mission Control'), 'Mission Control');
  });

  test('knows every name that the native code can give', () {
    final native = File('macos/Runner/ShortcutManager.swift');
    final names = [
      for (final match in RegExp(
        r'(?:return|\):|":) "([^"]+)"',
      ).allMatches(native.readAsStringSync()))
        match.group(1)!,
    ];
    final l10n = lookupAppLocalizations(const Locale('ru'));

    expect(names, containsAll(['Correction Shortcut', 'Copy', 'Screenshots']));
    for (final name in names) {
      // Spotlight has the same name in Russian.
      if (name == 'Spotlight') continue;
      expect(l10n.shortcutConflictName(name), isNot(name));
    }
  });
}
