import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';

/// Reads a complete model list from one of the two direct providers.
class ProviderModelsClient {
  /// Uses a separate transport per lookup so a key change can cancel it.
  ProviderModelsClient() : _client = http.Client();

  final http.Client _client;

  /// Releases the transport and cancels outstanding requests.
  void close() => _client.close();

  /// Reads stable model identifiers. Partial pages never reach the cache.
  Future<Set<String>> fetch(String provider, String key) async {
    final anthropic = provider == AppDefaults.anthropicProvider;
    final base = switch (provider) {
      AppDefaults.openAiProvider => ProviderCatalogService.openAiBaseUrl,
      AppDefaults.anthropicProvider => ProviderCatalogService.anthropicBaseUrl,
      _ => throw ArgumentError.value(provider),
    };
    final headers = anthropic
        ? {'x-api-key': key, 'anthropic-version': '2026-10-21'}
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
        await _client.send(request),
      );
      if (response.statusCode != 200) {
        throw http.ClientException('HTTP ${response.statusCode}');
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
