import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/model_catalog.dart';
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
  /// The app supplies a macOS transport. Tests inject a clock and mock client.
  ModelDiscovery({
    required http.Client Function() createClient,
    DateTime Function()? now,
  }) : _createClient = createClient,
       _now = now ?? DateTime.now;

  /// Only direct providers with a supported model-list API.
  static const Set<String> providers = {
    AppDefaults.openAiProvider,
    AppDefaults.anthropicProvider,
  };

  static const _ttl = Duration(days: 1);
  static final Logger _log = getLogger('ModelDiscovery');
  final DateTime Function() _now;
  final http.Client Function() _createClient;
  final _settings = SettingsService();
  final _pending =
      <String, ({ProviderModelsClient client, Future<ModelRefresh> result})>{};
  final _timers = <String, Timer>{};
  bool _running = false;

  /// Starts background checks, including for long-running menu bar sessions.
  void start() {
    if (_running) return;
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
    final pending = _pending[provider];
    if (pending != null && !keyChanged) return pending.result;
    pending?.client.close();
    _timers.remove(provider)?.cancel();
    final client = ProviderModelsClient(_createClient);
    final result = _refresh(provider, client, force, keyChanged).whenComplete(
      () {
        if (_pending[provider]?.client == client) {
          _pending.remove(provider);
          client.close();
        }
      },
    );
    _pending[provider] = (client: client, result: result);
    return result;
  }

  Future<ModelRefresh> _refresh(
    String provider,
    ProviderModelsClient client,
    bool force,
    bool keyChanged,
  ) async {
    try {
      final cache = await ModelListCache.read(provider);
      if (_pending[provider]?.client != client) return ModelRefresh.skipped;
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
      if (key.isEmpty || _pending[provider]?.client != client) {
        return ModelRefresh.skipped;
      }
      final ids = await client
          .fetch(provider, key)
          .timeout(const Duration(seconds: 15));
      final latest = ModelFamilies.latest(provider, ids);
      if (latest.isEmpty) throw const FormatException('No supported models');

      final selected = await _settings.getProvider() == provider
          ? await _settings.getModel()
          : null;
      final previous =
          cache?.ids ??
          ModelCatalog.builtInModels(provider).map((entry) => entry.slug);
      final next = ModelListCache.refreshed(
        ids: latest,
        updated: _now(),
        previousIds: [...previous, ?cache?.retained],
        customSlugs: selected == null
            ? const {}
            : await const ModelCatalogService().customSlugs(provider),
        selected: selected,
      );
      if (_pending[provider]?.client != client) return ModelRefresh.skipped;
      await next.save(provider);
      if (_pending[provider]?.client != client) return ModelRefresh.skipped;
      final added = latest.toSet().difference(previous.toSet()).length;
      final removed = previous.toSet().difference(latest.toSet()).length;
      if (cache == null || added != 0 || removed != 0) {
        _log.info(
          'Updated $provider models (${latest.length} total, '
          '$added added, $removed removed).',
        );
      }
      _schedule(provider, _ttl);
      notifyListeners();
      return ModelRefresh.updated;
    } on Exception catch (error) {
      if (_pending[provider]?.client != client) return ModelRefresh.skipped;
      // Only the safe summary reaches app.log. The exception goes to debug.
      final reason = switch (error) {
        ModelListHttpException(:final statusCode) => 'HTTP $statusCode',
        TimeoutException() => 'timeout',
        FormatException() => 'invalid response',
        SocketException() || http.ClientException() => 'network error',
        _ => error.runtimeType.toString(),
      };
      _log.warning('Model refresh failed for $provider ($reason).', error);
      _schedule(provider, _ttl);
      return ModelRefresh.failed;
    }
  }

  /// Cancels provider checks outside direct mode.
  void stop() {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _running = false;
    for (final pending in _pending.values) {
      pending.client.close();
    }
    _pending.clear();
    _timers.clear();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}

/// Shares the app-owned discovery service across Settings visits.
class ModelDiscoveryScope extends InheritedWidget {
  /// Provides the same instance for the lifetime of the app.
  const ModelDiscoveryScope({
    required this.discovery,
    required super.child,
    super.key,
  });

  /// Shared service, owned and disposed by the root widget.
  final ModelDiscovery discovery;

  /// Standalone Settings screens can be used without automatic refresh.
  static ModelDiscovery? read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<ModelDiscoveryScope>()?.discovery;

  @override
  bool updateShouldNotify(ModelDiscoveryScope oldWidget) =>
      discovery != oldWidget.discovery;
}
