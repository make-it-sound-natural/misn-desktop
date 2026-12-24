import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/l10n/target_profile_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const builtInProfiles = TargetProfileService.builtInProfiles;

  test('names a built-in profile in the language of the app', () {
    final l10n = lookupAppLocalizations(const Locale('ru'));

    expect(
      [
        for (final profile in builtInProfiles)
          l10n.targetProfileLocalName(profile),
      ],
      [
        'американский английский',
        'британский английский',
        'на языке исходного текста',
        'испанский',
        'французский',
        'немецкий',
        'португальский',
        'русский',
        'арабский',
        'японский',
        'китайский',
      ],
    );
  });

  test('knows every built-in profile in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      if (locale.languageCode == 'en') continue;
      final l10n = lookupAppLocalizations(locale);
      final names = {
        for (final profile in builtInProfiles)
          l10n.targetProfileLocalName(profile),
      };
      expect(names, hasLength(builtInProfiles.length), reason: '$locale');
      expect(names, isNot(contains(null)), reason: '$locale');
    }
  });

  test('every language finds a profile by either name', () async {
    SharedPreferences.setMockInitialValues({});
    final service = TargetProfileService();
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final profile in builtInProfiles) {
        for (final name in [
          profile.name,
          ?l10n.targetProfileLocalName(profile),
        ]) {
          final found = await service.searchProfiles(
            name.toUpperCase(),
            localNameOf: l10n.targetProfileLocalName,
          );
          expect(found, contains(profile), reason: '$locale: $name');
        }
      }
    }
  });

  test('does not repeat the English name in English', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final profile in builtInProfiles) {
      expect(l10n.targetProfileLocalName(profile), isNull);
    }
  });

  test('leaves the name of an own profile alone', () {
    const own = TargetProfile(
      id: 'spanish',
      name: 'My Spanish',
      instruction: 'Write like a friend from Madrid.',
      source: TargetProfileSource.custom,
    );
    final l10n = lookupAppLocalizations(const Locale('ru'));

    expect(l10n.targetProfileLocalName(own), isNull);
  });
}
