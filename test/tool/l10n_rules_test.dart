import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/l10n_rules.dart';

void main() {
  const template = {
    '@@locale': 'en',
    'greeting': 'Hello {name}',
    '@greeting': {
      'placeholders': {'name': <String, Object?>{}},
    },
    'casual': 'Casual',
  };

  Map<String, List<String>> problemsOf(
    Map<String, Object?> texts, {
    String locale = 'de',
  }) => findProblems(
    {'greeting': 'Hallo {name}', 'casual': 'Casual', ...texts},
    template: {
      ...template,
      for (final name in texts.keys) name: template[name] ?? 'English',
    },
    locale: locale,
  );

  test('has nothing to say about a good translation', () {
    expect(problemsOf({}), isEmpty);
  });

  test('misses a text and finds one too many', () {
    expect(
      findProblems(
        {'casual': 'Casual', 'old': 'Alt'},
        template: template,
        locale: 'de',
      ),
      {
        'missing': ['greeting'],
        'extra': ['old'],
      },
    );
  });

  for (final (rule, text, locale) in [
    ('untranslated', 'English', 'de'),
    ('spelling of "API key"', 'Der API Key', 'de'),
    ('stray spaces', 'Zwei  Leerzeichen', 'de'),
    ('stray spaces', 'Am Ende ', 'de'),
    ('stray spaces', 'Was ?', 'fr'),
    ('stray spaces', 'Eins , zwei', 'de'),
    ('another word for a style', 'Die Variante', 'de'),
    ('another word for a style', 'Вариант по умолчанию', 'ru'),
    ('keys not from left to right', 'اضغط ⌘K الآن', 'ar'),
  ]) {
    test('finds "$text": $rule', () {
      expect(problemsOf({'it': text}, locale: locale), {
        rule: ['it'],
      });
    });
  }

  test('finds a value that got lost', () {
    expect(problemsOf({'greeting': 'Hallo'}), {
      'a value is lost': ['greeting'],
    });
  });

  test('takes keys between left-to-right marks', () {
    expect(
      problemsOf({'it': 'اضغط \u200E⌘K\u200E الآن'}, locale: 'ar'),
      isEmpty,
    );
  });

  final files = [
    for (final file in Directory('lib/l10n').listSync())
      if (file is File && file.path.endsWith('.arb')) file,
  ];
  for (final file in files) {
    test('${file.uri.pathSegments.last} follows the rules', () {
      Map<String, Object?> read(File file) =>
          jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
      final arb = read(file);

      expect(
        findProblems(
          arb,
          template: read(File('lib/l10n/app_en.arb')),
          locale: arb['@@locale']! as String,
        ),
        isEmpty,
      );
    });
  }
}
