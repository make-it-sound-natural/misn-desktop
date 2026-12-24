/// The texts of an ARB file by their names.
Map<String, String> textsOf(Map<String, Object?> arb) => {
  for (final MapEntry(:key, :value) in arb.entries)
    if (!key.startsWith('@')) key: value! as String,
};

/// Texts that may be the same in all languages.
const Set<String> _sharedTexts = {
  'balanced',
  'casual',
  'formal',
  'concise',
  'errorLabel',
  'shortcutCorrection',
  'targetProfileInstruction',
  'targetProfileName',
  'updates',
  'versionLabel',
  'pixelsUnit',
  'requestSpeedStandard',
  'releaseChannelStable',
  'modelSlugFormat',
  'providerMessage',
  'systemShortcutSpotlight',
};

/// Words that some languages once had for a style. It has one name everywhere.
const Map<String, List<String>> _otherWordsForStyle = {
  'ar': ['النوع', 'الصياغات', 'البدائل'],
  'de': ['variante'],
  'en': ['variant'],
  'es': ['variante'],
  'fr': ['variante'],
  'ja': ['バリアント', '候補'],
  'pt': ['variante'],
  'ru': ['вариант'],
  'zh': ['变体'],
};

/// What is wrong with the texts of an [arb] file in the language [locale]: the
/// names of the texts by the rule that they break. The [template] is the
/// English file, which has to follow the rules for its words as well.
Map<String, List<String>> findProblems(
  Map<String, Object?> arb, {
  required Map<String, Object?> template,
  required String locale,
}) {
  final texts = textsOf(arb);
  final english = textsOf(template);
  List<String> namesWhere(bool Function(String name, String text) isWrong) => [
    for (final MapEntry(:key, :value) in texts.entries)
      if (isWrong(key, value)) key,
  ];

  return {
    'missing': [...english.keys.where((name) => !texts.containsKey(name))],
    'extra': namesWhere((name, _) => !english.containsKey(name)),
    'untranslated': namesWhere(
      (name, text) =>
          locale != 'en' &&
          text == english[name] &&
          !_sharedTexts.contains(name),
    ),
    'a value is lost': namesWhere(
      (name, text) => _placeholders(
        template,
        name,
      ).any((value) => !text.contains(RegExp('\\{$value[},]'))),
    ),
    'spelling of "API key"': namesWhere(
      (_, text) => text.contains('API Key') || text.contains('API キー'),
    ),
    'stray spaces': namesWhere(_hasStraySpaces),
    'another word for a style': namesWhere(
      (_, text) =>
          _otherWordsForStyle[locale]?.any(text.toLowerCase().contains) ??
          false,
    ),
    if (locale == 'ar')
      'keys not from left to right': namesWhere((_, text) => _turnsKeys(text)),
  }..removeWhere((_, names) => names.isEmpty);
}

Iterable<String> _placeholders(Map<String, Object?> template, String name) {
  final about = template['@$name'] as Map<String, Object?>?;
  final placeholders = about?['placeholders'] as Map<String, Object?>?;
  return placeholders?.keys ?? const [];
}

bool _hasStraySpaces(String name, String text) {
  // This one stands between two names.
  if (name == 'providerListSeparator') return false;
  return text != text.trim() ||
      text.contains('  ') ||
      text.contains(RegExp(r' [,،、，。](\s|$)')) ||
      // French and German put a no-break space here, or the mark could stand
      // alone on the next line.
      text.contains(RegExp(' [:;?!»…]|« '));
}

/// The keys of a shortcut stand between two left-to-right marks.
bool _turnsKeys(String text) => RegExp(
  '(.?)[⌘⌥⌃⇧][⌘⌥⌃⇧↵⌫A-Z0-9]+(.?)',
).allMatches(text).any((keys) => keys[1] != '\u200E' || keys[2] != '\u200E');
