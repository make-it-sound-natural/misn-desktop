import 'dart:convert';

import 'package:make_it_sound_natural/constants/model_catalog.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/services/model_list_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Error thrown when a model catalog edit is invalid.
class ModelCatalogValidationException implements Exception {
  /// Creates a validation exception.
  const ModelCatalogValidationException(this.reason, this.message);

  /// Machine-readable cause, which the UI maps onto localized copy.
  final CatalogValidationReason reason;

  /// English sentence, for logs and as a last-resort fallback.
  final String message;

  @override
  String toString() => message;
}

/// Persists and resolves local LLM model catalogs.
class ModelCatalogService {
  /// Supply the active selection when resolving a retained older version.
  const ModelCatalogService({this.selection});

  /// Only this provider may display its retained selection.
  final ({String provider, String model})? selection;

  static const String _customModelsKey = 'llm_custom_models';
  static const String _hiddenModelsKey = 'llm_hidden_models';

  /// Slugs the user owns, including those also listed by the provider.
  Future<Set<String>> customSlugs(String provider) async => {
    for (final entry in await _customModels())
      if (entry.provider == provider) entry.slug,
  };

  /// Uses the provider list once available, otherwise the bundled list.
  /// Includes the retained selection and any manual entries.
  Future<List<LlmModelEntry>> allModels(String provider) async {
    final hidden = await _hiddenModelIds();
    final custom = await customSlugs(provider);
    final cached = await ModelListCache.read(provider);
    final managed =
        cached?.ids ??
        ModelCatalog.builtInModels(provider).map((model) => model.slug);
    final retained = cached?.retained;
    final keepSelection =
        retained != null && selection == (provider: provider, model: retained);
    final origin = cached == null
        ? ModelOrigin.bundled
        : ModelOrigin.discovered;
    // A matching custom entry keeps its editing controls and appears once,
    // in its family's position. Other custom models keep their original order.
    return [
      for (final slug in {...managed, if (keepSelection) retained, ...custom})
        LlmModelEntry(
          provider: provider,
          slug: slug,
          origin: custom.contains(slug) ? ModelOrigin.custom : origin,
          isHidden: hidden.contains(_modelId(provider, slug)),
        ),
    ];
  }

  /// Returns hidden slugs, including models no longer in the catalog.
  Future<Set<String>> hiddenSlugs(String provider) async {
    final prefix = '$provider::';
    return (await _hiddenModelIds())
        .where((id) => id.startsWith(prefix))
        .map((id) => id.substring(prefix.length))
        .toSet();
  }

  /// Removes custom entries while preserving shared model visibility.
  Future<void> removeCustomEntries({
    required String provider,
    required Set<String> slugs,
  }) async {
    final custom = await _customModels();
    final remaining = custom
        .where(
          (entry) => entry.provider != provider || !slugs.contains(entry.slug),
        )
        .toList();
    if (remaining.length != custom.length) {
      await _saveCustomModels(remaining);
    }
  }

  /// Forgets named hidden slugs without requiring a current model entry.
  Future<void> forgetHiddenSlugs({
    required String provider,
    required Set<String> slugs,
  }) async {
    final ids = await _hiddenModelIds();
    final removedIds = slugs.map((slug) => _modelId(provider, slug)).toSet();
    if (ids.intersection(removedIds).isNotEmpty) {
      ids.removeAll(removedIds);
      await _saveHiddenModelIds(ids);
    }
  }

  /// Returns visible model slugs for active selection.
  Future<List<String>> visibleModelSlugs(String provider) async {
    return (await allModels(provider))
        .where((entry) => !entry.isHidden)
        .map((entry) => entry.slug)
        .toList(growable: false);
  }

  /// Resolves the saved choice against the same snapshot the picker renders.
  /// A fallback to another provider must also change the request destination.
  static ({String provider, String model}) resolveSelection({
    required String provider,
    required String model,
    required Map<String, List<LlmModelEntry>> modelsByProvider,
  }) {
    final preferred = modelsByProvider[provider] ?? const <LlmModelEntry>[];
    final visible = preferred.where((entry) => !entry.isHidden);
    if (visible.any((entry) => entry.slug == model)) {
      return (provider: provider, model: model);
    }
    final fallback =
        visible.firstOrNull ??
        modelsByProvider.values
            .expand((entries) => entries)
            .where((entry) => !entry.isHidden)
            .firstOrNull;
    return fallback == null
        ? (provider: provider, model: '')
        : (provider: fallback.provider, model: fallback.slug);
  }

  /// Adds a user-managed model.
  Future<void> addCustomModel({
    required String provider,
    required String slug,
  }) async {
    final normalized = _normalizeSlug(slug);
    await _validateNewSlug(provider: provider, slug: normalized);
    final custom = await _customModels();
    await _saveCustomModels([
      ...custom,
      LlmModelEntry(provider: provider, slug: normalized),
    ]);
  }

  /// Edits a user-managed model slug.
  Future<void> editCustomModel({
    required String provider,
    required String oldSlug,
    required String newSlug,
  }) async {
    final normalized = _normalizeSlug(newSlug);
    final custom = await _customModels();
    final oldIndex = custom.indexWhere(
      (entry) => entry.provider == provider && entry.slug == oldSlug,
    );
    if (oldIndex == -1) {
      throw const ModelCatalogValidationException(
        CatalogValidationReason.notMutable,
        'Only custom models can be edited.',
      );
    }
    if (normalized != oldSlug) {
      await _validateNewSlug(
        provider: provider,
        slug: normalized,
        allowedExistingSlug: oldSlug,
      );
    }
    final updated = [...custom];
    updated[oldIndex] = updated[oldIndex].copyWith(slug: normalized);
    await _saveCustomModels(updated);
    await _renameHiddenModelId(
      provider: provider,
      oldSlug: oldSlug,
      newSlug: normalized,
    );
  }

  /// Deletes a user-managed model.
  Future<void> deleteCustomModel({
    required String provider,
    required String slug,
  }) async {
    final custom = await _customModels();
    final updated = custom
        .where((entry) => entry.provider != provider || entry.slug != slug)
        .toList(growable: false);
    if (updated.length == custom.length) {
      throw const ModelCatalogValidationException(
        CatalogValidationReason.notMutable,
        'Only custom models can be deleted.',
      );
    }
    await _saveCustomModels(updated);
    await _removeHiddenModelId(provider: provider, slug: slug);
  }

  /// Deletes all custom and hidden model state for [provider].
  Future<void> deleteProviderModels(String provider) async {
    final custom = await _customModels();
    await _saveCustomModels(
      custom.where((entry) => entry.provider != provider).toList(),
    );
    final hiddenIds = await _hiddenModelIds();
    hiddenIds.removeWhere((id) => id.startsWith('$provider::'));
    await _saveHiddenModelIds(hiddenIds);
  }

  /// Hiding a model must leave a visible alternative for its provider.
  static bool canHide(Iterable<LlmModelEntry> models, LlmModelEntry model) =>
      models.any(
        (other) =>
            other.provider == model.provider &&
            other.slug != model.slug &&
            !other.isHidden,
      );

  /// Updates model visibility for built-in or custom models.
  Future<void> setModelHidden({
    required String provider,
    required String slug,
    required bool hidden,
  }) async {
    final models = await allModels(provider);
    final model = models.where((entry) => entry.slug == slug).firstOrNull;
    if (model == null) {
      throw const ModelCatalogValidationException(
        CatalogValidationReason.notMutable,
        'Model does not exist.',
      );
    }
    if (hidden && !canHide(models, model)) {
      throw const ModelCatalogValidationException(
        CatalogValidationReason.modelVisibilityRequired,
        'Keep at least one model visible for this provider.',
      );
    }
    final ids = await _hiddenModelIds();
    final id = _modelId(provider, slug);
    if (hidden) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    await _saveHiddenModelIds(ids);
  }

  String _normalizeSlug(String slug) {
    final normalized = slug.trim();
    if (normalized.isEmpty) {
      throw const ModelCatalogValidationException(
        CatalogValidationReason.modelSlugRequired,
        'Model slug is required.',
      );
    }
    return normalized;
  }

  Future<void> _validateNewSlug({
    required String provider,
    required String slug,
    String? allowedExistingSlug,
  }) async {
    final exists = (await allModels(provider)).any((entry) {
      return entry.slug == slug && entry.slug != allowedExistingSlug;
    });
    if (exists) {
      throw const ModelCatalogValidationException(
        CatalogValidationReason.modelSlugDuplicate,
        'A model with this slug already exists.',
      );
    }
  }

  Future<List<LlmModelEntry>> _customModels() async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_customModelsKey) ?? const [];
    return values
        .map((value) {
          final decoded = jsonDecode(value) as Map<String, dynamic>;
          return LlmModelEntry.fromJson(decoded);
        })
        .where((entry) => entry.provider.isNotEmpty && entry.slug.isNotEmpty)
        .toList();
  }

  Future<void> _saveCustomModels(List<LlmModelEntry> models) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _customModelsKey,
      models.map((entry) => jsonEncode(entry.toJson())).toList(),
    );
  }

  Future<Set<String>> _hiddenModelIds() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(_hiddenModelsKey) ?? const []).toSet();
  }

  Future<void> _saveHiddenModelIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_hiddenModelsKey, ids.toList()..sort());
  }

  Future<void> _renameHiddenModelId({
    required String provider,
    required String oldSlug,
    required String newSlug,
  }) async {
    final ids = await _hiddenModelIds();
    final oldId = _modelId(provider, oldSlug);
    if (ids.remove(oldId)) {
      ids.add(_modelId(provider, newSlug));
      await _saveHiddenModelIds(ids);
    }
  }

  Future<void> _removeHiddenModelId({
    required String provider,
    required String slug,
  }) async {
    final ids = await _hiddenModelIds();
    if (ids.remove(_modelId(provider, slug))) {
      await _saveHiddenModelIds(ids);
    }
  }

  String _modelId(String provider, String slug) => '$provider::$slug';
}
