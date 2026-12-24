import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a style is called by the same word everywhere', () {
    const otherWords = {
      'ar': ['النوع', 'الصياغات', 'البدائل'],
      'de': ['Variante'],
      'en': ['variant'],
      'es': ['variante'],
      'fr': ['variante'],
      'ja': ['バリアント', '候補'],
      'pt': ['variante'],
      'ru': ['вариант'],
      'zh': ['变体'],
    };

    for (final MapEntry(key: language, value: words) in otherWords.entries) {
      final file = File('lib/l10n/app_$language.arb');
      final texts = jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      for (final MapEntry(:key, value: text) in texts.entries) {
        if (key.startsWith('@') || text is! String) continue;
        for (final word in words) {
          expect(
            text.toLowerCase(),
            isNot(contains(word.toLowerCase())),
            reason: '$language: $key',
          );
        }
      }
    }
  });
}
