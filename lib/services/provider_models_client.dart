import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';

/// HTTP status without potentially sensitive provider response content.
class ModelListHttpException implements Exception {
  /// Records an unsuccessful model-list request.
  const ModelListHttpException(this.statusCode);

  /// Status returned by the provider.
  final int statusCode;

  @override
  String toString() => 'HTTP $statusCode';
}

/// Reads a complete model list from one of the two direct providers.
class ProviderModelsClient {
  /// Each lookup owns a separate transport.
  ProviderModelsClient(this._createClient);

  final http.Client Function() _createClient;
  http.Client? _client;

  /// Releases the transport when the lookup finishes or is superseded.
  void close() => _client?.close();

  /// Collects every model ID before filtering. Partial lists are discarded.
  Future<Set<String>> fetch(String provider, String key) async {
    final client = _client ??= _createClient();
    final anthropic = provider == AppDefaults.anthropicProvider;
    final base = switch (provider) {
      AppDefaults.openAiProvider => ProviderCatalogService.openAiBaseUrl,
      AppDefaults.anthropicProvider => ProviderCatalogService.anthropicBaseUrl,
      _ => throw ArgumentError.value(provider),
    };
    final headers = anthropic
        ? {
            'x-api-key': key,
            'anthropic-version': AppDefaults.anthropicApiVersion,
          }
        : {'Authorization': 'Bearer $key'};
    final endpoint = Uri.parse('$base/models');
    final ids = <String>{};
    final cursors = <String>{};
    String? after;
    do {
      final url = anthropic
          ? endpoint.replace(
              queryParameters: {
                'limit': '1000',
                'after_id': ?after,
              },
            )
          : endpoint;
      final request = http.Request('GET', url)
        ..followRedirects = false
        ..headers.addAll(headers);
      final response = await http.Response.fromStream(
        await client.send(request),
      );
      if (response.statusCode != 200) {
        throw ModelListHttpException(response.statusCode);
      }
      final body = jsonDecode(utf8.decode(response.bodyBytes));
      if (body case {'data': final List<dynamic> data}) {
        for (final item in data) {
          if (item case {'id': final String id} when id.isNotEmpty) {
            ids.add(id);
          } else {
            throw const FormatException('Invalid model identifier');
          }
        }
      } else {
        throw const FormatException('Missing model list');
      }
      if (!anthropic) break;
      after = switch (body) {
        {'has_more': false} => null,
        {'has_more': true, 'last_id': final String cursor}
            when cursor.isNotEmpty && cursors.add(cursor) =>
          cursor,
        _ => throw const FormatException('Invalid model pagination'),
      };
    } while (after != null);
    return ids;
  }
}
