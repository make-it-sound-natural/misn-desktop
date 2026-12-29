import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/bubble_texts.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

void main() {
  test('shows hosted failures without provider secrets', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final texts = lookupAppLocalizations(locale).bubbleTexts;
      for (final key in [
        'misnSignIn',
        'misnQuota',
        'misnInput',
        'misnLength',
        'misnRate',
        'misnModel',
        'misnUnavailable',
      ]) {
        expect(texts[key], isNotEmpty);
        expect(texts[key], isNot(contains('API')));
      }
    }
  });

  test('the bubble has words for a refused guest', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final texts = lookupAppLocalizations(locale).bubbleTexts;
      for (final key in ['misnTerms', 'misnGuest', 'misnKeychain']) {
        expect(texts[key], isNotEmpty, reason: '$locale $key');
      }
    }
  });

  test('native finds every word under the name that Dart gives it', () {
    // Native falls back to English for a name that it does not find, so a
    // mistake would only show in another language.
    final source = File('macos/Runner/BubbleTexts.swift').readAsStringSync();
    final names = [
      for (final match in RegExp(r'read\("(\w+)"').allMatches(source))
        match.group(1),
    ];
    final styles = CorrectionVariantKind.values.map((kind) => kind.wireValue);

    final texts = lookupAppLocalizations(const Locale('en')).bubbleTexts;

    expect(texts.keys, unorderedEquals([...names, ...styles]));
  });

  test('has a word for everything in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final texts = lookupAppLocalizations(locale).bubbleTexts;
      expect(texts.values, everyElement(isNotEmpty), reason: '$locale');
    }
  });
}
