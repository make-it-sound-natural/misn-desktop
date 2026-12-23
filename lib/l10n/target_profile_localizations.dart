import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';

/// Names of the built-in target profiles in the language of the app.
extension TargetProfileLocalizations on AppLocalizations {
  /// What the language of the app calls [profile], whose own name is English.
  ///
  /// Null where that would add nothing: for profiles that the user made, and
  /// while the app itself speaks English.
  String? targetProfileLocalName(TargetProfile profile) {
    if (profile.isCustom) return null;
    final localName = switch (profile.id) {
      'americanEnglish' => languageAmericanEnglish,
      'britishEnglish' => languageBritishEnglish,
      'originalLanguage' => languageOriginal,
      'spanish' => languageSpanish,
      'french' => languageFrench,
      'german' => languageGerman,
      'portuguese' => languagePortuguese,
      'russian' => languageRussian,
      'arabic' => languageArabic,
      'japanese' => languageJapanese,
      'chinese' => languageChinese,
      _ => null,
    };
    return localName == profile.name ? null : localName;
  }
}
