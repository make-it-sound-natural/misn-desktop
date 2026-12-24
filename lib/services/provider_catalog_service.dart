import 'dart:convert';

import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/models/llm_provider_entry.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Error thrown when provider catalog edits are invalid.
class ProviderCatalogValidationException implements Exception {
  /// Creates a validation exception.
  const ProviderCatalogValidationException(this.reason, this.message);

  /// Machine-readable cause, which the UI maps onto localized copy.
  final CatalogValidationReason reason;

  /// English sentence, for logs and as a last-resort fallback.
  final String message;

  @override
  String toString() => message;
}

/// Does what has to be done before a provider is saved. When it throws, the
/// provider is not saved.
typedef BeforeSavingProvider = Future<void> Function(LlmProviderEntry provider);

/// Persists custom provider metadata and exposes all providers.
class ProviderCatalogService {
  static const String _customProvidersKey = 'llm_custom_providers';

  /// API root shared by the direct OpenAI provider and model discovery.
  static const openAiBaseUrl = 'https://api.openai.com/v1';

  /// API root shared by the direct Anthropic provider and model discovery.
  static const anthropicBaseUrl = 'https://api.anthropic.com/v1';

  static const List<LlmProviderEntry> _builtIns = [
    LlmProviderEntry(
      id: AppDefaults.openRouterProvider,
      displayName: 'OpenRouter',
      baseUrl: 'https://openrouter.ai/api/v1',
      isBuiltIn: true,
    ),
    LlmProviderEntry(
      id: AppDefaults.openAiProvider,
      displayName: 'OpenAI',
      baseUrl: openAiBaseUrl,
      isBuiltIn: true,
    ),
    LlmProviderEntry(
      id: AppDefaults.anthropicProvider,
      displayName: 'Anthropic',
      baseUrl: anthropicBaseUrl,
      isBuiltIn: true,
    ),
  ];

  /// Returns built-in providers followed by user-added providers.
  Future<List<LlmProviderEntry>> allProviders() async {
    return [..._builtIns, ...await customProviders()];
  }

  /// Returns only user-added providers.
  Future<List<LlmProviderEntry>> customProviders() async {
    final prefs = await SharedPreferences.getInstance();
    final values = prefs.getStringList(_customProvidersKey) ?? const [];
    return values
        .map((value) {
          try {
            final decoded = jsonDecode(value);
            if (decoded is! Map<String, Object?>) {
              return const LlmProviderEntry(
                id: '',
                displayName: '',
                baseUrl: '',
              );
            }
            return LlmProviderEntry.fromJson(decoded);
          } on FormatException {
            return const LlmProviderEntry(
              id: '',
              displayName: '',
              baseUrl: '',
            );
          }
        })
        .where((entry) {
          return entry.id.isNotEmpty &&
              entry.displayName.isNotEmpty &&
              entry.baseUrl.isNotEmpty;
        })
        .toList();
  }

  /// Adds a custom provider and returns the saved entry. [beforeSaving] gets it
  /// when its values are right.
  Future<LlmProviderEntry> addCustomProvider({
    required String displayName,
    required String baseUrl,
    BeforeSavingProvider? beforeSaving,
  }) async {
    _check(problemWithName(displayName));
    _check(problemWithUrl(baseUrl));
    final name = displayName.trim();
    final provider = LlmProviderEntry(
      id: await _generateProviderId(name),
      displayName: name,
      baseUrl: _withoutSlash(baseUrl),
    );
    await beforeSaving?.call(provider);
    await _saveCustomProviders([...await customProviders(), provider]);
    return provider;
  }

  /// What is wrong with the [name] of a provider, or null when it can be saved.
  static CatalogValidationReason? problemWithName(String name) {
    if (name.trim().isEmpty) {
      return CatalogValidationReason.providerNameRequired;
    }
    return _letterOrDigit.hasMatch(name)
        ? null
        : CatalogValidationReason.providerNameInvalid;
  }

  /// In any script, not only in the Latin one.
  static final RegExp _letterOrDigit = RegExp(
    r'[\p{L}\p{N}]',
    unicode: true,
  );

  /// What is wrong with the address [url] of a provider, or null when it can be
  /// saved.
  static CatalogValidationReason? problemWithUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return CatalogValidationReason.providerUrlRequired;
    final uri = Uri.tryParse(trimmed);
    final isUsable =
        uri != null &&
        !trimmed.contains(RegExp(r'\s')) &&
        uri.isScheme('https') &&
        uri.host.isNotEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
    return isUsable ? null : CatalogValidationReason.providerUrlInvalid;
  }

  static void _check(CatalogValidationReason? problem) {
    if (problem == null) return;
    throw ProviderCatalogValidationException(problem, switch (problem) {
      CatalogValidationReason.providerNameRequired =>
        'Provider name is required.',
      CatalogValidationReason.providerNameInvalid =>
        'Provider name must contain letters or numbers.',
      CatalogValidationReason.providerUrlRequired => 'Base URL is required.',
      CatalogValidationReason.providerUrlInvalid =>
        'Base URL must be a valid HTTPS URL.',
      _ => problem.name,
    });
  }

  static String _withoutSlash(String url) =>
      url.trim().replaceAll(RegExp(r'/+$'), '');

  /// Updates editable fields for a custom provider. [beforeSaving] gets it with
  /// the new values when they are right.
  Future<LlmProviderEntry> editCustomProvider({
    required String id,
    required String displayName,
    required String baseUrl,
    BeforeSavingProvider? beforeSaving,
  }) async {
    final custom = await customProviders();
    final index = custom.indexWhere((entry) => entry.id == id);
    if (index == -1) {
      throw const ProviderCatalogValidationException(
        CatalogValidationReason.notMutable,
        'Only custom providers can be edited.',
      );
    }
    _check(problemWithName(displayName));
    _check(problemWithUrl(baseUrl));
    final updated = custom[index].copyWith(
      displayName: displayName.trim(),
      baseUrl: _withoutSlash(baseUrl),
    );
    await beforeSaving?.call(updated);
    await _saveCustomProviders([
      for (final entry in await customProviders())
        entry.id == id ? updated : entry,
    ]);
    return updated;
  }

  /// Deletes a custom provider.
  Future<void> deleteCustomProvider(String id) async {
    final custom = await customProviders();
    final next = custom.where((entry) => entry.id != id).toList();
    if (next.length == custom.length) {
      throw const ProviderCatalogValidationException(
        CatalogValidationReason.notMutable,
        'Only custom providers can be deleted.',
      );
    }
    await _saveCustomProviders(next);
  }

  /// Resolves provider id to provider metadata.
  Future<LlmProviderEntry?> providerById(String id) async {
    for (final provider in await allProviders()) {
      if (provider.id == id) return provider;
    }
    return null;
  }

  Future<void> _saveCustomProviders(List<LlmProviderEntry> providers) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _customProvidersKey,
      providers.map((entry) => jsonEncode(entry.toJson())).toList(),
    );
  }

  Future<String> _generateProviderId(String displayName) async {
    final base = _slugify(displayName);
    final existing = (await allProviders()).map((entry) => entry.id).toSet();
    if (!existing.contains(base)) return base;
    var counter = 2;
    while (existing.contains('$base-$counter')) {
      counter += 1;
    }
    return '$base-$counter';
  }

  /// The Keychain knows a provider by its id, and takes only Latin letters and
  /// digits there. A name without them gets a general id.
  String _slugify(String displayName) {
    final slug = displayName
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'provider' : slug;
  }
}
