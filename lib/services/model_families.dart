import 'package:make_it_sound_natural/constants/app_defaults.dart';

/// Stable rewrite aliases only. Dated snapshots and previews are separate IDs.
abstract final class ModelFamilies {
  static final _openAi = RegExp(
    r'^gpt-(?<major>\d{1,3})(?:\.(?<minor>\d{1,3}))?-(?<family>[a-z]+)$',
  );
  static final _anthropic = RegExp(
    r'^claude-(?<family>[a-z]+)-(?<major>\d{1,3})(?:-(?<minor>\d{1,3}))?$',
  );

  /// Keeps two distinct numeric versions per family, newest first.
  static List<String> latest(String provider, Set<String> ids) {
    final openAi = provider == AppDefaults.openAiProvider;
    final pattern = openAi ? _openAi : _anthropic;
    // Match the bundled order. The first visible family is also the fallback
    // when the user hides the active model.
    final families = openAi
        ? const ['luna', 'terra', 'sol', 'astra']
        : const ['haiku', 'sonnet', 'opus', 'fable'];
    final versions = <String, Map<int, String>>{};
    for (final id in ids) {
      final match = pattern.firstMatch(id);
      if (match == null) continue;
      final family = match.namedGroup('family')!;
      if (!families.contains(family)) continue;
      final major = int.parse(match.namedGroup('major')!);
      final minor = int.parse(match.namedGroup('minor') ?? '0');
      // Each component has at most three digits. Treat 6 and 6.0 as aliases.
      final version = major * 1000 + minor;
      final entries = versions[family] ??= {};
      final alias = entries[version];
      if (alias == null || id.length < alias.length) entries[version] = id;
    }
    final result = <String>[];
    for (final family in families) {
      final entries = versions[family];
      if (entries == null) continue;
      final sorted = entries.keys.toList()..sort();
      for (final version in sorted.reversed.take(2)) {
        result.add(entries[version]!);
      }
    }
    return result;
  }
}
