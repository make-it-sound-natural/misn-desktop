import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Last complete provider response, reduced to supported model IDs.
class ModelListCache {
  /// A missing timestamp marks an offline list due for a refresh.
  const ModelListCache(this.ids, {this.updated, this.retained});

  /// Preserve an older, previously managed choice across consecutive
  /// refreshes. Custom entries already survive via the user's own list.
  factory ModelListCache.refreshed({
    required List<String> ids,
    required DateTime updated,
    required Iterable<String> previousIds,
    required Set<String> customSlugs,
    required String? selected,
  }) {
    final retain =
        selected != null &&
        !ids.contains(selected) &&
        !customSlugs.contains(selected) &&
        previousIds.contains(selected);
    return ModelListCache(
      ids,
      updated: updated,
      retained: retain ? selected : null,
    );
  }

  /// The two most recent versions per family.
  final List<String> ids;

  /// Last successful refresh with the current key.
  final DateTime? updated;

  /// An older model to keep only while it is selected.
  final String? retained;

  static String _key(String provider) => 'model_catalog_v1_$provider';

  /// Returns null until the first successful refresh.
  static Future<ModelListCache?> read(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(provider));
    if (raw == null) return null;
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final updated = data['updated'] as int?;
    return ModelListCache(
      (data['ids'] as List<dynamic>).cast<String>(),
      updated: updated == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(updated),
      retained: data['retained'] as String?,
    );
  }

  /// Saves the list and timestamp together so they cannot drift apart.
  Future<void> save(String provider) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      _key(provider),
      jsonEncode({
        'ids': ids,
        'updated': ?updated?.millisecondsSinceEpoch,
        'retained': ?retained,
      }),
    );
    if (!saved) throw Exception('Could not save model list');
  }
}
