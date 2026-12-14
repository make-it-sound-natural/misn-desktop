import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_families.dart';
import 'package:make_it_sound_natural/services/model_list_cache.dart';
import 'package:make_it_sound_natural/services/provider_models_client.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// Result of checking a provider's model list.
enum ModelRefresh {
  /// Cached list is still current, no key exists, or the key changed.
  skipped,

  /// A new list was saved.
  updated,

  /// The provider could not supply a usable list.
  failed,
}

/// Coordinates independent model refreshes across startup and Settings.
class ModelDiscovery extends ChangeNotifier {
  /// Uses a clock to expire the last successful result.
  ModelDiscovery({DateTime Function()? now}) : _now = now ?? DateTime.now;

  /// Shared so opening Settings joins an existing startup request.
  static final shared = ModelDiscovery();

  /// Only direct providers with a supported model-list API.
  static const Set<String> providers = {
    AppDefaults.openAiProvider,
    AppDefaults.anthropicProvider,
  };

  static const _ttl = Duration(days: 1);
  static final Logger _log = getLogger('ModelDiscovery');
  final DateTime Function() _now;
  final _settings = SettingsService();
  final _pending = <String, Future<ModelRefresh>>{};
  final _clients = <String, ProviderModelsClient>{};
  final _timers = <String, Timer>{};
  bool _running = false;

  /// Starts background checks, including for long-running menu bar sessions.
  void start() {
    _running = true;
    for (final provider in providers) {
      unawaited(refresh(provider));
    }
  }

  void _schedule(String provider, Duration delay) {
    if (!_running) return;
    _timers.remove(provider)?.cancel();
    _timers[provider] = Timer(delay, () => unawaited(refresh(provider)));
  }

  /// Checks a provider, bypassing freshness for manual or key-change requests.
  Future<ModelRefresh> refresh(
    String provider, {
    bool force = false,
    bool keyChanged = false,
  }) {
    if (!providers.contains(provider)) {
      return Future.value(ModelRefresh.skipped);
    }
    if (keyChanged) {
      _clients.remove(provider)?.close();
      _timers.remove(provider)?.cancel();
    } else {
      final pending = _pending[provider];
      if (pending != null) return pending;
    }
    final client = ProviderModelsClient();
    _clients[provider] = client;
    return _pending[provider] = _refresh(provider, client, force, keyChanged)
        .whenComplete(() {
          if (_clients[provider] == client) {
            _clients.remove(provider)?.close();
            unawaited(_pending.remove(provider));
          }
        });
  }

  Future<ModelRefresh> _refresh(
    String provider,
    ProviderModelsClient client,
    bool force,
    bool keyChanged,
  ) async {
    try {
      final cache = await ModelListCache.read(provider);
      if (_clients[provider] != client) return ModelRefresh.skipped;
      if (cache != null && keyChanged) {
        // Keep the offline list but retry on next open if the new key fails.
        await ModelListCache(
          cache.ids,
          retained: cache.retained,
        ).save(provider);
      }
      final updated = cache?.updated;
      if (!keyChanged && !force && updated != null) {
        final age = _now().difference(updated);
        if (!age.isNegative && age < _ttl) {
          _schedule(provider, _ttl - age);
          return ModelRefresh.skipped;
        }
      }
      final key = provider == AppDefaults.openAiProvider
          ? await _settings.getApiKey()
          : await _settings.getAnthropicApiKey();
      if (key.isEmpty || _clients[provider] != client) {
        return ModelRefresh.skipped;
      }
      final ids = await client
          .fetch(provider, key)
          .timeout(const Duration(seconds: 15));
      final latest = ModelFamilies.latest(provider, ids);
      if (latest.isEmpty) throw const FormatException('No supported models');

      // Keep a previously managed selection until the user switches away.
      // Custom models are stored independently and always merged at read time.
      final selected = await _settings.getModel();
      final retain =
          !latest.contains(selected) &&
          await _settings.getProvider() == provider &&
          (await ModelCatalogService().allModels(provider)).any(
            (model) => model.isBuiltIn && model.slug == selected,
          );
      if (_clients[provider] != client) return ModelRefresh.skipped;
      await ModelListCache(
        latest,
        updated: _now(),
        retained: retain ? selected : null,
      ).save(provider);
      if (_clients[provider] != client) return ModelRefresh.skipped;
      _schedule(provider, _ttl);
      notifyListeners();
      return ModelRefresh.updated;
    } on Exception catch (error) {
      if (_clients[provider] != client) return ModelRefresh.skipped;
      // Raw transport and parsing errors can contain sensitive response text.
      _log.warning(
        'Model refresh failed for $provider (${error.runtimeType}).',
      );
      _schedule(provider, _ttl);
      return ModelRefresh.failed;
    }
  }

  @override
  void dispose() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    for (final client in _clients.values) {
      client.close();
    }
    _clients.clear();
    _pending.clear();
    super.dispose();
  }
}
