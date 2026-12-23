import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/model_catalog_localizations.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';

void main() {
  AppLocalizations l10nOf(String language) =>
      lookupAppLocalizations(Locale(language));

  test('writes the average time as the language does', () {
    expect(l10nOf('en').averageTimeText(1.44), '1.4s avg');
    expect(l10nOf('ru').averageTimeText(12), contains('12,0'));
    expect(l10nOf('de').averageTimeText(0.05), contains('0,1'));
  });

  test('says every reason of the user in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final reason in CatalogValidationReason.values) {
        final text = l10n.catalogProblemText(reason, fallback: 'raw');
        expect(text, isNotEmpty);
        expect(
          text == 'raw',
          reason == CatalogValidationReason.notMutable,
          reason: '$reason in $locale',
        );
      }
    }
  });
}
