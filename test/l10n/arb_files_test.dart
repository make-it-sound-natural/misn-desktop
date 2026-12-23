import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Rules for translations that neither the generator nor `make l10n-check`
/// looks at.
void main() {
  final template = _read(File('lib/l10n/app_en.arb'));
  final files = Directory('lib/l10n')
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.arb'))
      .toList();

  test('finds the translations', () => expect(files, hasLength(9)));

  for (final file in files) {
    group(file.uri.pathSegments.last, () {
      final texts = {
        for (final MapEntry(:key, :value) in _read(file).entries)
          if (!key.startsWith('@')) key: value! as String,
      };

      test('keeps every value of the English text', () {
        texts.forEach((key, text) {
          for (final name in _placeholders(template, key)) {
            expect(text, matches('\\{$name[},]'), reason: key);
          }
        });
      });

      test('has one spelling of the API key', () {
        texts.forEach((key, text) {
          expect(text, isNot(contains('API Key')), reason: key);
          expect(text, isNot(contains('API キー')), reason: key);
        });
      });

      if (file.path.endsWith('_ar.arb')) {
        test('shows the keys of a shortcut from left to right', () {
          final keys = RegExp('(.?)[⌘⌥⌃⇧][⌘⌥⌃⇧↵⌫A-Z0-9]+(.?)');
          var count = 0;
          texts.forEach((key, text) {
            for (final shortcut in keys.allMatches(text)) {
              count++;
              expect(shortcut[1], '\u200E', reason: key);
              expect(shortcut[2], '\u200E', reason: key);
            }
          });
          expect(count, isPositive);
        });
      }

      test('has no stray spaces', () {
        texts.forEach((key, text) {
          // This one stands between two names.
          if (key == 'providerListSeparator') return;
          expect(text, text.trim(), reason: key);
          expect(text, isNot(contains('  ')), reason: key);
          expect(text, isNot(matches(r' [,،、，。](\s|$)')), reason: key);
          // French and German put a no-break space here, or the mark could
          // stand alone on the next line.
          expect(text, isNot(matches(' [:;?!»…]|« ')), reason: key);
        });
      });
    });
  }
}

Map<String, Object?> _read(File file) =>
    jsonDecode(file.readAsStringSync()) as Map<String, Object?>;

Iterable<String> _placeholders(Map<String, Object?> template, String key) {
  final about = template['@$key'] as Map<String, Object?>?;
  final placeholders = about?['placeholders'] as Map<String, Object?>?;
  return placeholders?.keys ?? const [];
}
