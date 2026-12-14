import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/services/model_catalog_migration.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/model_list_cache.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const openAi = AppDefaults.openAiProvider;
  const anthropic = AppDefaults.anthropicProvider;
  const astra = 'gpt-6.3-astra';
  const channel = MethodChannel(MethodChannelMethods.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const catalog = ModelCatalogService();
  final settings = SettingsService();
  late ModelDiscovery discovery;
  late DateTime now;
  late List<http.Request> requests;
  late Future<http.Response> Function(http.Request) respond;
  late String openAiKey;
  late String anthropicKey;

  http.Response models(List<String> ids, {String? next}) => http.Response(
    jsonEncode({
      'data': [
        for (final id in ids) {'id': id},
      ],
      'has_more': next != null,
      'last_id': next,
    }),
    200,
  );

  http.Client client() => MockClient((request) {
    requests.add(request);
    return respond(request);
  });

  Future<ModelRefresh> refresh(
    String provider, {
    bool force = false,
    bool keyChanged = false,
  }) => discovery.refresh(provider, force: force, keyChanged: keyChanged);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime.utc(2026, 12, 14);
    requests = [];
    discovery = ModelDiscovery(createClient: client, now: () => now);
    openAiKey = 'openai-test';
    anthropicKey = 'anthropic-test';
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        MethodChannelMethods.getStoredApiKey => openAiKey,
        MethodChannelMethods.getStoredAnthropicApiKey => anthropicKey,
        _ => null,
      },
    );
    respond = (request) async => request.url.host == 'api.openai.com'
        ? models([astra])
        : models(['claude-opus-5-5']);
  });

  tearDown(() {
    discovery.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  test(
    'ranks two numeric versions per OpenAI family and excludes variants',
    () async {
      respond = (_) async => models([
        'gpt-6-astra',
        astra,
        astra,
        'gpt-6.10-astra',
        'gpt-6.10-astra-2026-12-10',
        'gpt-6.4-astra-preview',
        'gpt-7-sol',
        'gpt-7.0-sol',
        'gpt-6.2-sol',
        'gpt-6.1-sol',
        'gpt-6.1-terra',
        'gpt-6-luna',
        'gpt-6.4-astra-audio',
        'gpt-image-1',
        'text-embedding-3-small',
        'openai/gpt-6.3-astra',
      ]);
      expect(await refresh(openAi), ModelRefresh.updated);
      final request = requests.single;
      expect(request.method, 'GET');
      expect(request.url.toString(), 'https://api.openai.com/v1/models');
      expect(request.headers['Authorization'], 'Bearer openai-test');
      expect(request.headers.containsKey('x-api-key'), isFalse);
      expect(request.body, isEmpty);
      expect(await catalog.visibleModelSlugs(openAi), [
        'gpt-6-luna',
        'gpt-6.1-terra',
        'gpt-7-sol',
        'gpt-6.2-sol',
        'gpt-6.10-astra',
        astra,
      ]);
      expect(
        (await catalog.allModels(
          openAi,
        )).every((m) => m.origin == ModelOrigin.discovered),
        isTrue,
      );
      expect(
        await catalog.visibleModelSlugs(AppDefaults.openRouterProvider),
        isNot(contains(astra)),
      );
    },
  );

  test('ranks across Anthropic pages without sending the OpenAI key', () async {
    respond = (request) async => request.url.queryParameters['after_id'] == null
        ? models([
            'claude-opus-5',
            'claude-opus-5-5',
            'claude-opus-5-5-20261210',
            'claude-haiku-5-5',
            'claude-fable-5-2',
          ], next: 'page-one')
        : models([
            'claude-opus-5-10',
            'claude-sonnet-5-5',
            'claude-haiku-6-preview',
            'claude-sonnet-4-20260512',
            'gpt-6-luna',
          ]);
    expect(await refresh(anthropic), ModelRefresh.updated);
    expect(requests, hasLength(2));
    expect(requests.last.url.queryParameters['after_id'], 'page-one');
    for (final request in requests) {
      expect(request.url.host, 'api.anthropic.com');
      expect(request.url.path, '/v1/models');
      expect(request.headers['x-api-key'], 'anthropic-test');
      expect(
        request.headers['anthropic-version'],
        AppDefaults.anthropicApiVersion,
      );
      expect(request.headers.containsKey('authorization'), isFalse);
    }
    expect(await catalog.visibleModelSlugs(anthropic), [
      'claude-haiku-5-5',
      'claude-sonnet-5-5',
      'claude-opus-5-10',
      'claude-opus-5-5',
      'claude-fable-5-2',
    ]);
  });

  test('only a previously managed selection survives outside the new list', () {
    String? retained(String? selected) => ModelListCache.refreshed(
      ids: [astra],
      updated: now,
      previousIds: ['old', 'custom', astra],
      customSlugs: {'custom'},
      selected: selected,
    ).retained;
    expect(retained('old'), 'old');
    for (final slug in [null, 'custom', astra, 'missing']) {
      expect(retained(slug), isNull);
    }
  });

  test(
    'logs HTTP status and catalog counts without keys or body text',
    () async {
      final records = <LogRecord>[];
      final subscription = Logger.root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      for (final status in [401, 429, 503]) {
        respond = (_) async =>
            http.Response('private provider message', status);
        expect(await refresh(openAi), ModelRefresh.failed);
        expect(records.last.message, contains('HTTP $status'));
        expect(records.last.error, isNotNull);
      }
      respond = (_) async => models([astra]);
      expect(await refresh(openAi), ModelRefresh.updated);
      expect(records.last.message, contains('1 total'));
      for (final record in records) {
        expect(record.message, isNot(contains('private provider message')));
        expect(record.message, isNot(contains(openAiKey)));
      }
    },
  );

  test('bad pagination never replaces a valid Anthropic catalog', () async {
    await refresh(anthropic);
    respond = (_) async => models(['claude-fable-5-2'], next: 'same');
    expect(await refresh(anthropic, force: true), ModelRefresh.failed);
    expect(requests, hasLength(3));
    expect(await catalog.visibleModelSlugs(anthropic), ['claude-opus-5-5']);
  });

  test(
    'does not request a list without a key or for unsupported providers',
    () async {
      openAiKey = '';
      anthropicKey = '';
      for (final id in [
        openAi,
        anthropic,
        AppDefaults.openRouterProvider,
        'custom',
      ]) {
        expect(await refresh(id, force: true), ModelRefresh.skipped);
      }
      expect(requests, isEmpty);
      expect(await catalog.visibleModelSlugs(openAi), contains('gpt-6-astra'));
    },
  );

  test(
    'expires per provider after a day and honors manual and key refreshes',
    () async {
      await refresh(openAi);
      now = now.add(const Duration(hours: 23));
      expect(await refresh(openAi), ModelRefresh.skipped);
      await refresh(anthropic);
      now = now.add(const Duration(hours: 1));
      expect(await refresh(openAi), ModelRefresh.updated);
      expect(await refresh(anthropic), ModelRefresh.skipped);
      expect(await refresh(anthropic, force: true), ModelRefresh.updated);
      openAiKey = 'replacement';
      expect(await refresh(openAi, keyChanged: true), ModelRefresh.updated);
      expect(requests, hasLength(5));
      expect(requests.last.headers['Authorization'], 'Bearer replacement');
    },
  );

  test(
    'preserves selected and manually added versions outside the latest two',
    () async {
      await settings.setProvider(openAi);
      await settings.setModel('gpt-6-astra');
      await catalog.addCustomModel(provider: openAi, slug: 'gpt-6.1-astra');
      await catalog.addCustomModel(provider: openAi, slug: 'gpt-6.2-astra');
      respond = (_) async =>
          models([astra, 'gpt-6.2-astra', 'gpt-6.1-astra', 'gpt-6-astra']);
      await refresh(openAi);
      await ModelCatalogMigration().run();
      final entries = await const ModelCatalogService(
        selection: (provider: openAi, model: 'gpt-6-astra'),
      ).allModels(openAi);
      expect(entries.map((m) => m.slug), [
        astra,
        'gpt-6.2-astra',
        'gpt-6-astra',
        'gpt-6.1-astra',
      ]);
      expect(entries.where((m) => m.isCustom).map((m) => m.slug), [
        'gpt-6.2-astra',
        'gpt-6.1-astra',
      ]);
      expect(await settings.getModel(), 'gpt-6-astra');
      await settings.setModel(astra);
      expect(
        await catalog.visibleModelSlugs(openAi),
        isNot(contains('gpt-6-astra')),
      );
      respond = (_) async => models(['gpt-7-astra']);
      await refresh(openAi, force: true);
      expect(
        await const ModelCatalogService(
          selection: (provider: openAi, model: astra),
        ).visibleModelSlugs(openAi),
        contains(astra),
      );
    },
  );

  test(
    'hiding a version does not hide the next release or backfill a third',
    () async {
      respond = (_) async => models([astra, 'gpt-6.2-astra']);
      await refresh(openAi);
      await catalog.setModelHidden(provider: openAi, slug: astra, hidden: true);
      respond = (_) async => models(['gpt-6.4-astra', astra, 'gpt-6.2-astra']);
      await refresh(openAi, force: true);
      expect(await catalog.visibleModelSlugs(openAi), ['gpt-6.4-astra']);
      expect((await catalog.allModels(openAi)).last.isHidden, isTrue);
    },
  );

  test(
    'keeps the last good list on offline, malformed and empty responses',
    () async {
      await refresh(openAi);
      now = now.add(const Duration(days: 2));
      respond = (_) async => throw http.ClientException('offline');
      expect(await refresh(openAi), ModelRefresh.failed);
      for (final failure in [
        http.Response('unauthorized', 401),
        http.Response('{', 200),
        http.Response('{"data":[{"id":"gpt-7-sol"},{}]}', 200),
        models([]),
        models(['whisper-1']),
      ]) {
        respond = (_) async => failure;
        expect(await refresh(openAi), ModelRefresh.failed);
        expect(await catalog.visibleModelSlugs(openAi), [astra]);
      }
      respond = (_) async => models(['gpt-7-sol']);
      expect(await refresh(openAi), ModelRefresh.updated);
      expect(await catalog.visibleModelSlugs(openAi), ['gpt-7-sol']);
    },
  );

  test('deleting a retired custom model removes its last copy', () async {
    await settings.setProvider(openAi);
    await settings.setModel(astra);
    await catalog.addCustomModel(provider: openAi, slug: astra);
    await refresh(openAi);
    respond = (_) async => models(['gpt-7-astra', 'gpt-6.4-astra', astra]);
    await refresh(openAi, force: true);
    expect(await catalog.visibleModelSlugs(openAi), contains(astra));
    await catalog.deleteCustomModel(provider: openAi, slug: astra);
    expect(await catalog.visibleModelSlugs(openAi), isNot(contains(astra)));
  });

  test('failed key replacement keeps the list and retries on open', () async {
    await refresh(openAi);
    openAiKey = 'replacement';
    respond = (_) async => http.Response('offline', 503);
    expect(await refresh(openAi, keyChanged: true), ModelRefresh.failed);
    expect(await catalog.visibleModelSlugs(openAi), [astra]);
    respond = (_) async => models(['gpt-7-astra']);
    expect(await refresh(openAi), ModelRefresh.updated);
    expect(await catalog.visibleModelSlugs(openAi), ['gpt-7-astra']);
  });

  test('a late response cannot overwrite a newer key’s catalog', () async {
    final started = Completer<void>();
    final pending = Completer<http.Response>();
    respond = (_) {
      started.complete();
      return pending.future;
    };
    final first = refresh(openAi);
    await started.future;
    final joined = refresh(openAi);
    openAiKey = 'replacement';
    respond = (_) async => models([astra]);
    await refresh(openAi, keyChanged: true);
    pending.complete(models(['gpt-7-sol']));
    expect(await first, ModelRefresh.skipped);
    expect(await joined, ModelRefresh.skipped);
    expect(requests, hasLength(2));
    expect(await catalog.visibleModelSlugs(openAi), [astra]);
  });

  testWidgets(
    'startup and day boundary refresh without blocking other providers',
    (tester) async {
      final slow = Completer<http.Response>();
      respond = (request) async => request.url.host == 'api.openai.com'
          ? slow.future
          : models(['claude-fable-5-2']);
      final running = ModelDiscovery(createClient: client, now: () => now);
      try {
        running.start();
        await tester.pump();
        expect(await catalog.visibleModelSlugs(anthropic), [
          'claude-fable-5-2',
        ]);
        expect(
          await catalog.visibleModelSlugs(openAi),
          contains('gpt-6-astra'),
        );
        slow.complete(models([astra]));
        await tester.pump();
        expect(await catalog.visibleModelSlugs(openAi), [astra]);
        now = now.add(const Duration(days: 1));
        await tester.pump(const Duration(days: 1));
        expect(requests, hasLength(4));
      } finally {
        running.dispose();
      }
    },
  );
}
