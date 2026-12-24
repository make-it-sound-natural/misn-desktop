import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/catalog_validation_reason.dart';
import 'package:make_it_sound_natural/models/llm_model_entry.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/ai_provider_settings.dart';
import 'package:make_it_sound_natural/screens/settings/ai_provider/provider_listing.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/services/provider_catalog_service.dart';
import 'package:make_it_sound_natural/services/speed_tracking_service.dart';

import '../../../services/native_side_stub.dart';
import 'provider_test_support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late ProviderWorld world;
  late NativeSideStub native;
  late ModelDiscovery discovery;
  late int reloads;

  Future<AiProviderSettings> open({ModelDiscovery? discovery}) async {
    final settings = AiProviderSettings(
      discovery: discovery,
      onReload: () => reloads++,
    );
    addTearDown(settings.dispose);
    // What is still being saved belongs to this test.
    addTearDown(pumpEventQueue);
    await settings.open();
    return settings;
  }

  ProviderListing listingOf(AiProviderSettings settings, String id) =>
      settings.providers.singleWhere((provider) => provider.id == id);

  List<String> slugsOf(AiProviderSettings settings, String id) => [
    for (final model in listingOf(settings, id).models) model.slug,
  ];

  setUp(() async {
    reloads = 0;
    usePreferences();
    await SpeedTrackingService().clearAll();
    usePreferences();
    world = ProviderWorld();
    native = world.native;
    discovery = world.discovery;
  });

  group('opening', () {
    test('reads providers, keys, refusals, models and times', () async {
      usePreferences(
        more: {
          'provider_auth_failure_openai': refusalOf(openAi),
          'llm_hidden_models': ['openai::gpt-6-astra'],
        },
      );
      await SpeedTrackingService().recordTime(llama, 1);
      await SpeedTrackingService().recordTime(llama, 2);

      final settings = await open();

      expect(settings.isLoaded, isTrue);
      expect(
        [for (final provider in settings.providers) provider.name],
        ['OpenRouter', 'OpenAI', 'Anthropic', 'Gateway'],
      );
      expect(
        [for (final provider in settings.providers) provider.keyStatus],
        [
          ApiKeyStatus.missing,
          ApiKeyStatus.saved,
          ApiKeyStatus.saved,
          ApiKeyStatus.saved,
        ],
      );
      expect(listingOf(settings, openAi).refusal, 'No auth');
      expect(listingOf(settings, gateway).refusal, isNull);
      expect(listingOf(settings, openAi).models.last.isHidden, isTrue);
      expect(settings.selection, (provider: gateway, model: llama));
      expect(settings.selectedProvider, listingOf(settings, gateway));
      expect(settings.averageSecondsOf(llama), 1.5);
      expect(settings.averageSecondsOf('gpt-6-luna'), isNull);
      expect(reloads, 1);
    });

    test('a locked Keychain is not a missing key', () async {
      native.answers[MethodChannelMethods.getStoredApiKey] = () =>
          throw lockedKeychain;

      final settings = await open();

      expect(listingOf(settings, openAi).keyStatus, ApiKeyStatus.locked);
      expect(listingOf(settings, anthropic).keyStatus, ApiKeyStatus.saved);
    });

    test('clears a selection that is gone, also in native', () async {
      usePreferences(provider: openAi, model: 'gpt-1');

      final settings = await open();

      expect(settings.selection, ModelCatalogService.noSelection);
      expect(await saved('api_provider'), '');
      expect(await saved('openai_model'), '');
      expect(native.argumentsOf(MethodChannelMethods.setProvider), ['']);
    });

    test('tells native the address of an own provider', () async {
      const address = {
        'provider': gateway,
        'baseUrl': 'https://llm.example.com/v1',
      };
      await open();
      expect(
        native.argumentsOf(MethodChannelMethods.setCustomProviderConfig),
        [address],
      );

      // Native keeps the key that it has, and that belongs to this address.
      native.answers[MethodChannelMethods.getStoredCustomProviderApiKey] = () =>
          throw lockedKeychain;
      await open();
      expect(
        native.argumentsOf(MethodChannelMethods.setCustomProviderConfig),
        [address, address],
      );
    });

    test('fetches the lists of all providers with a key', () async {
      native.answers[MethodChannelMethods.getStoredAnthropicApiKey] = () => '';
      final hosts = <String>[];
      world.respond = (request) async {
        hosts.add(request.url.host);
        return modelList(['gpt-6.2-sol']);
      };

      final settings = await open(discovery: discovery);
      final hasList = Completer<void>();
      settings.addListener(() {
        if (slugsOf(settings, openAi).contains('gpt-6.2-sol') &&
            !hasList.isCompleted) {
          hasList.complete();
        }
      });
      await hasList.future;

      expect(hosts, ['api.openai.com']);
      expect(
        listingOf(settings, openAi).models.first.origin,
        ModelOrigin.discovered,
      );
    });
  });

  group('the selection', () {
    test('is shown at once and saved together with its provider', () async {
      final settings = await open();
      final shown = <ModelSelection>[];
      settings.addListener(() => shown.add(settings.selection));

      await settings.select((provider: openAi, model: 'gpt-6-luna'));

      expect(shown.first, (provider: openAi, model: 'gpt-6-luna'));
      expect(await saved('api_provider'), openAi);
      expect(await saved('openai_model'), 'gpt-6-luna');
      expect(native.argumentsOf(MethodChannelMethods.setProvider), [openAi]);
      expect(native.argumentsOf(MethodChannelMethods.setModel), hasLength(1));
      expect(reloads, 2);
    });

    test('survives a reload while it is being saved', () async {
      final settings = await open();
      final isSaving = Completer<void>();
      final goOn = Completer<Object?>();
      native.answers[MethodChannelMethods.setProvider] = () {
        if (!isSaving.isCompleted) isSaving.complete();
        return goOn.future;
      };

      final selecting = settings.select((
        provider: openAi,
        model: 'gpt-6-luna',
      ));
      await isSaving.future;
      // The provider is saved, but the model beside it is still the old one.
      final toggling = settings.toggleModel(
        listingOf(settings, openAi).models.last,
      );
      await pumpEventQueue();
      goOn.complete();
      await Future.wait([selecting, toggling]);

      expect(settings.selection, (provider: openAi, model: 'gpt-6-luna'));
      expect(await saved('api_provider'), openAi);
      expect(await saved('openai_model'), 'gpt-6-luna');
      expect(listingOf(settings, openAi).models.last.isHidden, isTrue);
    });

    test('stays when the chosen model is gone meanwhile', () async {
      final settings = await open();

      await settings.select((provider: openAi, model: 'gpt-1'));

      expect(settings.selection, (provider: gateway, model: llama));
      expect(await saved('api_provider'), gateway);
      expect(await saved('openai_model'), llama);
      expect(native.argumentsOf(MethodChannelMethods.setModel), isEmpty);
    });

    test('is cleared when its model gets hidden', () async {
      final settings = await open();

      await settings.toggleModel(listingOf(settings, gateway).models.single);

      expect(settings.selection, ModelCatalogService.noSelection);
      expect(settings.selectedProvider, isNull);
      expect(await saved('openai_model'), '');
    });

    test('an old model is listed only as long as it is selected', () async {
      usePreferences(
        provider: openAi,
        model: 'gpt-5',
        more: {
          'model_catalog_v1_openai': jsonEncode({
            'ids': ['gpt-6-luna'],
            'updated': DateTime.now().millisecondsSinceEpoch,
            'retained': 'gpt-5',
          }),
        },
      );
      final settings = await open();
      expect(slugsOf(settings, openAi), ['gpt-6-luna', 'gpt-5']);

      await settings.select((provider: openAi, model: 'gpt-6-luna'));

      expect(slugsOf(settings, openAi), ['gpt-6-luna']);
    });

    test('follows a model that gets another name', () async {
      final settings = await open();

      await settings.saveModel(
        provider: gateway,
        slug: 'llama-5',
        old: llama,
      );

      expect(settings.selection, (provider: gateway, model: 'llama-5'));
      expect(await saved('openai_model'), 'llama-5');
    });
  });

  group('what is missing', () {
    test('is nothing when the selected model can rewrite', () async {
      expect((await open()).missing, isNull);
    });

    test('is not said while there is a model to select', () async {
      native.answers[MethodChannelMethods.getStoredApiKey] = () => '';
      usePreferences(provider: '', model: '');

      expect((await open()).missing, isNull);
    });

    test('is the key of the selected provider', () async {
      native.answers[MethodChannelMethods.getStoredApiKey] = () => '';
      expect((await open()).missing, isNull, reason: 'another provider');

      native.answers[MethodChannelMethods.getStoredCustomProviderApiKey] = () =>
          '';
      expect((await open()).missing, MissingSetup.key);
    });

    test('is the Keychain when it does not hand out that key', () async {
      native.answers[MethodChannelMethods.getStoredCustomProviderApiKey] = () =>
          throw lockedKeychain;

      expect((await open()).missing, MissingSetup.keychain);
    });

    test('is a visible model when all are hidden', () async {
      final settings = await open();
      for (final provider in settings.providers.toList()) {
        for (final model in provider.models) {
          await settings.toggleModel(model);
        }
      }

      expect(settings.missing, MissingSetup.visibleModels);
      expect(settings.selection, ModelCatalogService.noSelection);
    });
  });

  group('a key', () {
    for (final (provider, method) in [
      (openAi, MethodChannelMethods.storeApiKey),
      (anthropic, MethodChannelMethods.storeAnthropicApiKey),
      (openRouter, MethodChannelMethods.storeOpenRouterApiKey),
    ]) {
      test('of $provider is saved and makes up for a refusal', () async {
        usePreferences(
          more: {'provider_auth_failure_$provider': refusalOf(provider)},
        );
        final settings = await open();
        expect(listingOf(settings, provider).refusal, isNotNull);

        await settings.saveKey(provider, 'new-key');

        expect(native.argumentsOf(method), ['new-key']);
        expect(listingOf(settings, provider).refusal, isNull);
      });
    }

    test('of an own provider is saved, and deleted when empty', () async {
      final settings = await open();

      await settings.saveKey(gateway, 'new-key');
      await settings.saveKey(gateway, '');

      expect(
        native.argumentsOf(MethodChannelMethods.storeCustomProviderApiKey),
        [
          {'provider': gateway, 'apiKey': 'new-key'},
        ],
      );
      expect(
        native.argumentsOf(
          MethodChannelMethods.deleteStoredCustomProviderApiKey,
        ),
        [
          {'provider': gateway},
        ],
      );
    });

    test('that the Keychain refuses leaves everything as it is', () async {
      usePreferences(
        more: {'provider_auth_failure_openai': refusalOf(openAi)},
      );
      final settings = await open();
      native.answers[MethodChannelMethods.storeApiKey] = () =>
          throw lockedKeychain;

      await expectLater(
        settings.saveKey(openAi, 'new-key'),
        throwsA(isA<PlatformException>()),
      );
      expect(listingOf(settings, openAi).refusal, 'No auth');

      // The next change is not held up by the error.
      await settings.select((provider: openAi, model: 'gpt-6-luna'));
      expect(await saved('openai_model'), 'gpt-6-luna');
    });

    test('that turns out to be wrong is marked right away', () async {
      final settings = await open();

      await native.send(MethodChannelMethods.onRewriteFailed, {
        'provider': gateway,
        'reason': 'auth',
        'message': 'No auth',
      });
      await pumpEventQueue();
      expect(listingOf(settings, gateway).refusal, 'No auth');
      expect(reloads, 2);

      await native.send(
        MethodChannelMethods.onVariantsGenerated,
        '---BALANCED---\nDone.',
      );
      await pumpEventQueue();
      expect(listingOf(settings, gateway).refusal, isNull);
    });
  });

  group('a provider', () {
    const url = 'https://api.example.com/v1';

    test('is added with its key', () async {
      final settings = await open();

      await settings.saveProvider(name: 'Mine', baseUrl: url, key: 'my-key');

      expect(settings.providers.last.name, 'Mine');
      expect(
        native
            .argumentsOf(MethodChannelMethods.storeCustomProviderApiKey)
            .single,
        {'provider': 'mine', 'apiKey': 'my-key', 'baseUrl': url},
      );
    });

    test('is added without a key', () async {
      final settings = await open();

      await settings.saveProvider(name: 'Mine', baseUrl: url, key: '');

      expect(settings.providers.last.name, 'Mine');
      expect(
        native.argumentsOf(MethodChannelMethods.storeCustomProviderApiKey),
        isEmpty,
      );
    });

    test('gets new values, and native hears of the address', () async {
      final settings = await open();

      await settings.saveProvider(
        name: 'Mine',
        baseUrl: url,
        key: '',
        old: listingOf(settings, gateway).entry,
      );

      expect(listingOf(settings, gateway).name, 'Mine');
      expect(
        native.argumentsOf(MethodChannelMethods.setCustomProviderConfig).last,
        {'provider': gateway, 'baseUrl': url},
      );
    });

    for (final isSelected in [true, false]) {
      test('tells native a new address together with the new key when it is '
          '${isSelected ? '' : 'not '}selected', () async {
        usePreferences(
          provider: isSelected ? gateway : openAi,
          model: isSelected ? llama : 'gpt-6-luna',
        );
        final settings = await open();
        native.calls.clear();

        await settings.saveProvider(
          name: 'Gateway',
          baseUrl: url,
          key: 'new-key',
          old: listingOf(settings, gateway).entry,
        );

        final told = [
          for (final call in native.calls)
            if (call.method == MethodChannelMethods.setCustomProviderConfig ||
                call.method == MethodChannelMethods.storeCustomProviderApiKey)
              call.arguments,
        ];
        expect(
          told.first,
          {'provider': gateway, 'apiKey': 'new-key', 'baseUrl': url},
        );
      });
    }

    test(
      'leaves native the old address when its new key is not saved',
      () async {
        final settings = await open();
        native.answers[MethodChannelMethods.storeCustomProviderApiKey] = () =>
            throw lockedKeychain;

        await expectLater(
          settings.saveProvider(
            name: 'Gateway',
            baseUrl: url,
            key: 'new-key',
            old: listingOf(settings, gateway).entry,
          ),
          throwsA(isA<PlatformException>()),
        );

        expect(
          native.argumentsOf(MethodChannelMethods.setCustomProviderConfig).last,
          {'provider': gateway, 'baseUrl': 'https://llm.example.com/v1'},
        );
        expect(
          native.argumentsOf(MethodChannelMethods.setCustomProviderConfig),
          isNot(contains(containsPair('baseUrl', url))),
          reason: 'the old key would go there',
        );
      },
    );

    test('takes over no key that an earlier one has left', () async {
      final settings = await open();
      native.calls.clear();

      // Without Latin letters both would have the same id.
      await settings.saveProvider(name: 'Мой', baseUrl: url, key: '');

      final id = settings.providers.last.id;
      final told = [
        for (final call in native.calls)
          if (call.method ==
                  MethodChannelMethods.deleteStoredCustomProviderApiKey ||
              call.method == MethodChannelMethods.setCustomProviderConfig)
            call.arguments,
      ];
      expect(told.take(2), [
        {'provider': id},
        {'provider': id, 'baseUrl': url},
      ]);
    });

    test('is not added while the key of an earlier one stays', () async {
      final settings = await open();
      final before = [for (final provider in settings.providers) provider.id];
      native.answers[MethodChannelMethods.deleteStoredCustomProviderApiKey] =
          () => throw lockedKeychain;

      await expectLater(
        settings.saveProvider(name: 'Mine', baseUrl: url, key: ''),
        throwsA(isA<PlatformException>()),
      );

      expect(
        native.argumentsOf(MethodChannelMethods.setCustomProviderConfig),
        isNot(contains(containsPair('baseUrl', url))),
      );
      await settings.open();
      expect([for (final provider in settings.providers) provider.id], before);
    });

    test('keeps its key when only the address is new', () async {
      final settings = await open();

      await settings.saveProvider(
        name: 'Gateway',
        baseUrl: url,
        key: '',
        old: listingOf(settings, gateway).entry,
      );

      expect(
        native.argumentsOf(
          MethodChannelMethods.deleteStoredCustomProviderApiKey,
        ),
        isEmpty,
      );
    });

    test('with wrong values is refused with the reason', () async {
      final settings = await open();

      await expectLater(
        settings.saveProvider(
          name: 'Mine',
          baseUrl: 'http://a.test',
          key: '',
        ),
        throwsA(
          isA<ProviderCatalogValidationException>().having(
            (error) => error.reason,
            'reason',
            CatalogValidationReason.providerUrlInvalid,
          ),
        ),
      );
    });

    test('is not saved without the key that belongs to it', () async {
      final settings = await open();
      native.answers[MethodChannelMethods.storeCustomProviderApiKey] = () =>
          throw lockedKeychain;

      await expectLater(
        settings.saveProvider(name: 'Mine', baseUrl: url, key: 'my-key'),
        throwsA(isA<PlatformException>()),
      );
      await expectLater(
        settings.saveProvider(
          name: 'Mine',
          baseUrl: url,
          key: 'my-key',
          old: listingOf(settings, gateway).entry,
        ),
        throwsA(isA<PlatformException>()),
      );

      final own = await ProviderCatalogService().customProviders();
      expect(own.single.displayName, 'Gateway');
      expect(own.single.baseUrl, 'https://llm.example.com/v1');
    });

    for (final (:name, :address) in [
      (name: '🙂', address: 'https://llm.example.com/v1'),
      (name: 'Gateway', address: 'https://llm.example.com/my models'),
    ]) {
      test('stays as it was when the Keychain does not take its key, also as '
          '"$name" at $address', () async {
        // Such values were taken by an earlier version.
        final before = [
          jsonEncode({'id': gateway, 'displayName': name, 'baseUrl': address}),
        ];
        usePreferences(more: {'llm_custom_providers': before});
        final settings = await open();
        native.answers[MethodChannelMethods.storeCustomProviderApiKey] = () =>
            throw lockedKeychain;

        await expectLater(
          settings.saveProvider(
            name: 'Mine',
            baseUrl: url,
            key: 'my-key',
            old: listingOf(settings, gateway).entry,
          ),
          throwsA(isA<PlatformException>()),
        );

        expect(await saved('llm_custom_providers'), before);
      });
    }

    for (final isNew in [true, false]) {
      test('is not saved before its key when it is '
          '${isNew ? 'new' : 'changed'}', () async {
        final settings = await open();
        final before = await saved('llm_custom_providers');
        Object? meanwhile;
        native.answers[MethodChannelMethods.storeCustomProviderApiKey] =
            () async {
              meanwhile = await saved('llm_custom_providers');
              return null;
            };

        await settings.saveProvider(
          name: 'Mine',
          baseUrl: url,
          key: 'my-key',
          old: isNew ? null : listingOf(settings, gateway).entry,
        );

        expect(meanwhile, before);
        final own = await ProviderCatalogService().customProviders();
        expect(own.last.baseUrl, url);
      });
    }

    test('gets no key when its values are wrong', () async {
      final settings = await open();

      for (final old in [null, listingOf(settings, gateway).entry]) {
        await expectLater(
          settings.saveProvider(
            name: 'Mine',
            baseUrl: 'http://a.test',
            key: 'my-key',
            old: old,
          ),
          throwsA(isA<ProviderCatalogValidationException>()),
        );
      }

      expect(
        native.argumentsOf(MethodChannelMethods.storeCustomProviderApiKey),
        isEmpty,
      );
    });

    test('is deleted with its models and its key', () async {
      final settings = await open();

      await settings.deleteProvider(gateway);

      expect(settings.providers, hasLength(3));
      expect(settings.selection, ModelCatalogService.noSelection);
      expect(await saved('llm_custom_models'), isEmpty);
      expect(
        native.argumentsOf(
          MethodChannelMethods.deleteStoredCustomProviderApiKey,
        ),
        hasLength(1),
      );
    });

    test('stays when the Keychain does not delete its key', () async {
      final settings = await open();
      native.answers[MethodChannelMethods.deleteStoredCustomProviderApiKey] =
          () => throw lockedKeychain;

      await expectLater(
        settings.deleteProvider(gateway),
        throwsA(isA<PlatformException>()),
      );

      expect(await saved('llm_custom_providers'), hasLength(1));
      expect(await saved('llm_custom_models'), hasLength(1));
    });
  });

  group('models', () {
    test('are added and deleted', () async {
      final settings = await open();

      await settings.saveModel(provider: gateway, slug: 'mixtral');
      expect(slugsOf(settings, gateway), [llama, 'mixtral']);

      await settings.deleteModel(listingOf(settings, gateway).models.last);
      expect(slugsOf(settings, gateway), [llama]);
    });

    test('cannot have the same name twice', () async {
      final settings = await open();

      await expectLater(
        settings.saveModel(provider: gateway, slug: llama),
        throwsA(isA<ModelCatalogValidationException>()),
      );
    });

    test('that are hidden twice in a row are both hidden', () async {
      final settings = await open();
      final models = listingOf(settings, openAi).models;

      await Future.wait([
        settings.toggleModel(models[0]),
        settings.toggleModel(models[1]),
      ]);

      expect(
        [
          for (final model in listingOf(settings, openAi).models)
            model.isHidden,
        ],
        [true, true, false, false],
      );
    });
  });

  group('a refresh', () {
    test('says who has not answered', () async {
      final settings = await open(discovery: discovery);
      await pumpEventQueue();
      world.respond = (request) async => request.url.host == 'api.openai.com'
          ? modelList(['gpt-6.2-sol'])
          : http.Response('no', 500);
      final busy = <bool>[];
      settings.addListener(() => busy.add(settings.isRefreshing));

      final result = await settings.refreshModels();
      await pumpEventQueue();

      expect(result!.hasNews, isTrue);
      expect(result.failed, ['Anthropic']);
      expect(busy.first, isTrue);
      expect(busy.last, isFalse);
      expect(slugsOf(settings, openAi), ['gpt-6.2-sol']);
    });

    test('is not started twice', () async {
      final settings = await open(discovery: discovery);
      await pumpEventQueue();
      world.respond = (_) async =>
          modelList(['gpt-6.2-sol', 'claude-opus-5-5']);

      final first = settings.refreshModels();

      expect(settings.isRefreshing, isTrue);
      expect(await settings.refreshModels(), isNull);
      expect((await first)!.failed, isEmpty);
    });

    test('needs a provider with a key', () async {
      native.answers[MethodChannelMethods.getStoredApiKey] = () => '';
      native.answers[MethodChannelMethods.getStoredAnthropicApiKey] = () =>
          throw lockedKeychain;

      expect((await open(discovery: discovery)).canRefresh, isFalse);
      expect((await open()).canRefresh, isFalse);
    });

    test('for a new key asks only a provider that can answer', () async {
      final settings = await open(discovery: discovery);
      await pumpEventQueue();
      world.respond = (_) async => modelList(['gpt-6.2-sol']);

      expect(await settings.refreshForNewKey(gateway), isNull);
      expect(await settings.refreshForNewKey(openAi), ModelRefresh.updated);
    });
  });

  test('saves to the end what was begun before the page was left', () async {
    final settings = AiProviderSettings();
    await settings.open();
    var isTold = false;
    settings.addListener(() => isTold = true);

    final selecting = settings.select((provider: openAi, model: 'gpt-6-luna'));
    settings.dispose();
    await selecting;

    expect(isTold, isFalse);
    expect(await saved('api_provider'), openAi);
    expect(await saved('openai_model'), 'gpt-6-luna');
  });
}
