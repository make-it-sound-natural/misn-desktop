import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/models/llm_provider_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/speed_tracking_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// The providers, their keys and models, and the model that rewrites.
///
/// Everything that changes them is here. Whoever listens is told as soon as
/// there is something new to show.
///
/// Changes and reloads run one after the other. Otherwise a reload could find
/// the provider of a new selection beside the model of the old one, and would
/// clear a selection that it cannot find.
class AiProviderSettings extends ChangeNotifier {
  /// Nothing is known before [open]. Without a [discovery] the lists of models
  /// cannot be refreshed. [onReload] is called after everything has been read
  /// again.
  AiProviderSettings({ModelDiscovery? discovery, VoidCallback? onReload})
    : _discovery = discovery,
      _onReload = onReload {
    _discovery?.addListener(_reload);
    _news = [
      SettingsService.authFailureChanges.listen((_) => _reload()),
      _speeds.statsUpdatedStream.listen((_) => _reload()),
    ];
  }

  static final Logger _log = getLogger('AiProviderSettings');

  final ModelDiscovery? _discovery;
  final VoidCallback? _onReload;
  final _settings = SettingsService();
  final _shortcuts = ShortcutService();
  final _speeds = SpeedTrackingService();
  final _providerCatalog = ProviderCatalogService();

  /// A rewrite that ends proves that a key works or that it is wrong, and
  /// changes how long its model takes on average.
  late final List<StreamSubscription<void>> _news;

  Future<void> _lastChange = Future.value();
  bool _isDisposed = false;

  List<ProviderListing>? _providers;
  ModelSelection _selection = ModelCatalogService.noSelection;
  Map<String, double> _averageSeconds = const {};
  bool _isRefreshing = false;

  /// Whether everything has been read for the first time.
  bool get isLoaded => _providers != null;

  /// All providers: those of the app, then those of the user.
  List<ProviderListing> get providers => _providers ?? const [];

  /// The model that rewrites. It is listed and not hidden.
  ModelSelection get selection => _selection;

  /// The provider of [selection], or null when there is none.
  ProviderListing? get selectedProvider => providers
      .where((provider) => provider.id == _selection.provider)
      .firstOrNull;

  /// What is missing before the selected model can rewrite, or null. When no
  /// model is selected, there has to be at least one to select.
  MissingSetup? get missing {
    if (providers.every((provider) => provider.models.isEmpty)) {
      return MissingSetup.models;
    }
    if (providers.every((provider) => provider.visibleModels.isEmpty)) {
      return MissingSetup.visibleModels;
    }
    return switch (selectedProvider?.keyStatus) {
      ApiKeyStatus.missing => MissingSetup.key,
      ApiKeyStatus.locked => MissingSetup.keychain,
      ApiKeyStatus.saved || null => null,
    };
  }

  /// How long the model [slug] takes on average, or null when nobody knows.
  double? averageSecondsOf(String slug) => _averageSeconds[slug];

  /// Whether [refreshModels] is at work.
  bool get isRefreshing => _isRefreshing;

  /// Whether there is a provider that can list its models.
  bool get canRefresh => _discovery != null && _refreshable.isNotEmpty;

  /// The providers that say which models they have, when they get a key.
  Iterable<ProviderListing> get _refreshable => providers.where(
    (provider) =>
        ModelDiscovery.providers.contains(provider.id) &&
        provider.keyStatus == ApiKeyStatus.saved,
  );

  ModelCatalogService get _modelCatalog =>
      ModelCatalogService(selection: _selection);

  /// Reads everything. Lists of models that are out of date are fetched again
  /// afterwards.
  Future<void> open() async {
    await _inTurn(_load);
    if (_isDisposed) return;
    for (final provider in _refreshable) {
      unawaited(_discovery?.refresh(provider.id));
    }
  }

  void _reload() => unawaited(_inTurn(_load));

  /// Makes [selection] the model that rewrites. Does nothing when a new list
  /// has come without it while the menu was open.
  Future<void> select(ModelSelection selection) => _change(() async {
    if (!_isListed(selection.provider, selection.model)) return;
    _selection = selection;
    _notify();
    await _saveSelection(selection);
  });

  /// Saves a provider of the user: a new one, or the changed [old] one. An
  /// empty [key] changes nothing about the key.
  ///
  /// Throws a [ProviderCatalogValidationException] when the values are wrong,
  /// and a [PlatformException] when the Keychain does not take the key, or does
  /// not delete the one that an earlier provider has left. Then nothing is
  /// saved.
  Future<void> saveProvider({
    required String name,
    required String baseUrl,
    required String key,
    LlmProviderEntry? old,
  }) => _change(() async {
    final saved = old == null
        ? await _providerCatalog.addCustomProvider(
            displayName: name,
            baseUrl: baseUrl,
          )
        : await _saveOver(old, name: name, baseUrl: baseUrl);
    try {
      if (key.isNotEmpty) {
        // With its address, or for a moment one of them would be there with
        // the old one of the other.
        await _settings.setCustomProviderApiKey(
          saved.id,
          key,
          baseUrl: saved.baseUrl,
        );
      } else if (old == null) {
        // The id comes from the name, so an earlier provider can have had it.
        // Its key must not go to the new address.
        await _settings.deleteCustomProviderApiKey(saved.id);
      }
    } on PlatformException {
      if (old == null) {
        await _providerCatalog.deleteCustomProvider(saved.id);
      } else {
        await _saveOver(old, name: old.displayName, baseUrl: old.baseUrl);
      }
      rethrow;
    }
    if (key.isEmpty) await _shareAddress(saved);
  });

  Future<LlmProviderEntry> _saveOver(
    LlmProviderEntry old, {
    required String name,
    required String baseUrl,
  }) => _providerCatalog.editCustomProvider(
    id: old.id,
    displayName: name,
    baseUrl: baseUrl,
  );

  /// Deletes a provider of the user with its models and its key.
  ///
  /// Throws a [PlatformException] when the Keychain does not delete the key.
  /// Then nothing is deleted.
  Future<void> deleteProvider(String provider) => _change(() async {
    if (!_isListed(provider)) return;
    await _settings.deleteCustomProviderApiKey(provider);
    await _modelCatalog.deleteProviderModels(provider);
    await _providerCatalog.deleteCustomProvider(provider);
  });

  /// Saves the [key] of [provider]. An empty one deletes the saved key.
  ///
  /// Throws a [PlatformException] when the Keychain does not take it.
  Future<void> saveKey(String provider, String key) => _change(() async {
    await switch (provider) {
      AppDefaults.openRouterProvider => _settings.setOpenRouterApiKey(key),
      AppDefaults.openAiProvider => _settings.setApiKey(key),
      AppDefaults.anthropicProvider => _settings.setAnthropicApiKey(key),
      _ when key.isEmpty => _settings.deleteCustomProviderApiKey(provider),
      _ => _settings.setCustomProviderApiKey(provider, key),
    };
    await _settings.clearProviderAuthFailure(provider);
  });

  /// Saves a model of the user: a new one, or the one that was called [old].
  ///
  /// Throws a [ModelCatalogValidationException] when [slug] is wrong.
  Future<void> saveModel({
    required String provider,
    required String slug,
    String? old,
  }) => _change(() async {
    if (old == null) {
      await _modelCatalog.addCustomModel(provider: provider, slug: slug);
      return;
    }
    await _modelCatalog.editCustomModel(
      provider: provider,
      oldSlug: old,
      newSlug: slug,
    );
    if (_selection == (provider: provider, model: old)) {
      await _saveSelection((provider: provider, model: slug));
    }
  });

  /// Deletes a model of the user.
  ///
  /// Throws a [ModelCatalogValidationException] when it is not one.
  Future<void> deleteModel(LlmModelEntry model) => _change(() async {
    if (!_isListed(model.provider, model.slug)) return;
    await _modelCatalog.deleteCustomModel(
      provider: model.provider,
      slug: model.slug,
    );
  });

  /// Whether [provider], and its model [slug], is still there. While the
  /// Keychain is slow, the user can ask twice to delete the same thing.
  bool _isListed(String provider, [String? slug]) => providers.any(
    (listed) =>
        listed.id == provider &&
        (slug == null || listed.models.any((model) => model.slug == slug)),
  );

  /// Offers [model] in the menu, or hides it there.
  ///
  /// Throws a [ModelCatalogValidationException] when it is not listed any
  /// more.
  Future<void> toggleModel(LlmModelEntry model) => _change(
    () => _modelCatalog.setModelHidden(
      provider: model.provider,
      slug: model.slug,
      hidden: !model.isHidden,
    ),
  );

  /// Asks every provider that can tell for its models.
  ///
  /// The result says whether there is a new list, and which providers have not
  /// answered. It is null when this is going on already.
  Future<({bool hasNews, List<String> failed})?> refreshModels() async {
    final discovery = _discovery;
    if (discovery == null || _isRefreshing) return null;
    _isRefreshing = true;
    _notify();
    final asked = _refreshable.toList();
    final results = await Future.wait([
      for (final provider in asked) discovery.refresh(provider.id, force: true),
    ]);
    _isRefreshing = false;
    _notify();
    return (
      hasNews: results.contains(ModelRefresh.updated),
      failed: [
        for (final (index, result) in results.indexed)
          if (result == ModelRefresh.failed) asked[index].name,
      ],
    );
  }

  /// Fetches the models that the new key of [provider] can use. The result is
  /// null for a provider that does not list its models.
  Future<ModelRefresh?> refreshForNewKey(String provider) async =>
      ModelDiscovery.providers.contains(provider)
      ? _discovery?.refresh(provider, keyChanged: true)
      : null;

  /// Saves something, then reads everything again.
  Future<void> _change(Future<void> Function() save) => _inTurn(() async {
    await save();
    await _load();
  });

  /// Runs [action] when everything before it is done.
  Future<void> _inTurn(Future<void> Function() action) {
    final result = _lastChange.then((_) => action());
    // An error is for the one who has asked, not for the next in line.
    _lastChange = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _load() async {
    final entries = await _providerCatalog.allProviders();
    // A list of models can arrive while the Keychain answers. All the rest is
    // read after the keys, so it is never older than that list.
    final keys = await Future.wait(entries.map(_keyStatusOf));
    final stats = await _speeds.getAllStats();
    final saved = (
      provider: await _settings.getProvider(),
      model: await _settings.getModel(),
    );
    final catalog = ModelCatalogService(selection: saved);
    final providers = [
      for (final (index, entry) in entries.indexed)
        ProviderListing(
          entry: entry,
          keyStatus: keys[index],
          refusal: (await _settings.getProviderAuthFailure(entry.id))?.message,
          models: await catalog.allModels(entry.id),
        ),
    ];
    final selection = ModelCatalogService.resolveSelection(
      provider: saved.provider,
      model: saved.model,
      models: [for (final provider in providers) ...provider.models],
    );
    if (selection != saved) {
      // The model is gone or hidden. A model that was only kept because it was
      // selected is not listed any longer now.
      await _saveSelection(selection);
      return _load();
    }
    _providers = providers;
    _selection = selection;
    _averageSeconds = {
      for (final MapEntry(:key, :value) in stats.entries) key: ?value.avg,
    };
    _notify();
    for (final entry in entries.where((entry) => !entry.isBuiltIn)) {
      await _shareAddress(entry);
    }
    _onReload?.call();
  }

  Future<ApiKeyStatus> _keyStatusOf(LlmProviderEntry provider) async {
    try {
      return await _settings.hasApiKey(provider.id)
          ? ApiKeyStatus.saved
          : ApiKeyStatus.missing;
    } on PlatformException catch (error) {
      _log.warning('Could not check the key of a provider', error);
      return ApiKeyStatus.locked;
    }
  }

  Future<void> _saveSelection(ModelSelection selection) async {
    final (:provider, :model) = selection;
    await _settings.setProvider(provider);
    await _shortcuts.setProvider(provider);
    await _settings.setModel(model);
    await _shortcuts.setModel(provider: provider, model: model);
  }

  /// Native knows the providers of the app, but has to be told the address of
  /// one that the user has added. The keys it has read itself.
  Future<void> _shareAddress(LlmProviderEntry provider) =>
      _shortcuts.setCustomProviderConfig(
        provider: provider.id,
        baseUrl: provider.baseUrl,
      );

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  /// What is being saved is still saved to its end.
  @override
  void dispose() {
    _isDisposed = true;
    _discovery?.removeListener(_reload);
    for (final subscription in _news) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
