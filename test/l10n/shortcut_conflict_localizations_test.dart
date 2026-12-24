import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/shortcut_conflict_localizations.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';

void main() {
  test('names a taken shortcut in the language of the app', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));

    expect(l10n.shortcutOwnerName(ShortcutOwner.correction), 'Исправление');
    expect(l10n.shortcutOwnerName(ShortcutOwner.copy), 'Скопировать');
    expect(l10n.shortcutOwnerName(ShortcutOwner.closeWindow), 'Закрыть окно');
  });

  test('knows every name that the native code can give', () {
    final native = File(
      'macos/Runner/ShortcutManager.swift',
    ).readAsStringSync();
    final owners = RegExp(
      r'enum ShortcutOwner: String, CaseIterable \{(.*?)\n\}',
      dotAll: true,
    ).firstMatch(native)!.group(1)!;
    final names = [
      for (final line in RegExp('case (.+)').allMatches(owners))
        ...line.group(1)!.split(', '),
    ];

    expect(names, ShortcutOwner.values.map((owner) => owner.name));
  });
}
