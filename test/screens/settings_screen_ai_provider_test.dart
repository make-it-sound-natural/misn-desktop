import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/widgets/app_popup_select.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<MethodCall> methodCalls;
  late Map<String, String> secureValues;

  void setupSettings({
    String? provider = 'openrouter',
    String? model = 'google/gemini-3-flash-preview',
    String openAiKey = 'openai-key',
    String openRouterKey = 'openrouter-key',
    String customProviderKey = 'custom-key',
    List<String> customProviders = const [],
    List<String> customModels = const [],
    List<String> hiddenModels = const [],
    String requestSpeed = 'standard',
  }) {
    methodCalls = [];
    secureValues = {
      'openai': openAiKey,
      'openrouter': openRouterKey,
      'tokenguard': customProviderKey,
    };
    final initialValues = <String, Object>{
      'app_shortcut': AppDefaults.correctionShortcut,
      'app_shortcut_replace': AppDefaults.replaceShortcut,
      'app_shortcut_append': AppDefaults.appendShortcut,
      'default_variant': AppDefaults.variant,
      'custom_prompt': '',
      'request_speed': requestSpeed,
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
      if (customProviders.isNotEmpty) 'llm_custom_providers': customProviders,
      if (customModels.isNotEmpty) 'llm_custom_models': customModels,
      if (hiddenModels.isNotEmpty) 'llm_hidden_models': hiddenModels,
    };
    if (provider != null) {
      initialValues['api_provider'] = provider;
    }
    if (model != null) {
      initialValues['openai_model'] = model;
    }
    SharedPreferences.setMockInitialValues(initialValues);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(MethodChannelMethods.channelName),
          (call) async {
            methodCalls.add(call);
            switch (call.method) {
              case MethodChannelMethods.getStoredApiKey:
                return secureValues['openai'];
              case MethodChannelMethods.getStoredOpenRouterApiKey:
                return secureValues['openrouter'];
              case MethodChannelMethods.storeApiKey:
                secureValues['openai'] = call.arguments as String;
                return null;
              case MethodChannelMethods.storeOpenRouterApiKey:
                secureValues['openrouter'] = call.arguments as String;
                return null;
              case MethodChannelMethods.getStoredAnthropicApiKey:
                return secureValues[AppDefaults.anthropicProvider];
              case MethodChannelMethods.storeAnthropicApiKey:
                secureValues[AppDefaults.anthropicProvider] =
                    call.arguments as String;
                return null;
              case MethodChannelMethods.getStoredCustomProviderApiKey:
                final args = Map<String, Object?>.from(call.arguments! as Map);
                return secureValues[args['provider']! as String] ?? '';
              case MethodChannelMethods.storeCustomProviderApiKey:
                final args = Map<String, Object?>.from(call.arguments! as Map);
                secureValues[args['provider']! as String] =
                    args['apiKey']! as String;
                return null;
              case MethodChannelMethods.deleteStoredCustomProviderApiKey:
                final args = Map<String, Object?>.from(call.arguments! as Map);
                secureValues.remove(args['provider']! as String);
                return null;
              case MethodChannelMethods.checkAccessibilityPermissions:
                return true;
              case MethodChannelMethods.getDefaultPrompt:
                return 'Default prompt';
              case 'getAppVersion':
                return {'version': '1.0.0', 'build': '1'};
              default:
                return null;
            }
          },
        );
  }

  AppPopupSelect<String> modelPicker(WidgetTester tester) =>
      tester.widget<AppPopupSelect<String>>(
        find.byKey(const Key('apiProvider-modelPicker')),
      );

  Future<void> pumpSettings(
    WidgetTester tester, {
    DateTime Function()? now,
    MockClientHandler? onRequest,
    Locale locale = const Locale('en'),
  }) async {
    final discovery = ModelDiscovery(
      createClient: () => MockClient(
        onRequest ?? (_) async => http.Response('offline', 503),
      ),
      now: now,
    );
    addTearDown(discovery.dispose);
    await tester.binding.setSurfaceSize(const Size(1536, 1024));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ModelDiscoveryScope(
        discovery: discovery,
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: const SettingsScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> openAddProviderDialog(WidgetTester tester) async {
    await tester.ensureVisible(
      find.byKey(const Key('apiProvider-addProvider')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apiProvider-addProvider')));
    await tester.pumpAndSettle();
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(MethodChannelMethods.channelName),
          null,
        );
  });

  Future<void> openAddModelDialog(WidgetTester tester) async {
    await tester.ensureVisible(find.byKey(const Key('apiProvider-addModel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('apiProvider-addModel')));
    await tester.pumpAndSettle();
  }

  Future<void> tapRowAction(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  testWidgets('reasoning picker persists all levels and restores selection', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);
    final picker = find.byKey(const Key('apiProvider-reasoningPicker'));
    expect(
      tester.widget<AppPopupSelect<ReasoningEffort>>(picker).value,
      AppDefaults.reasoningEffort,
    );
    final labels = {
      ReasoningEffort.none: 'None',
      ReasoningEffort.low: 'Low (default)',
      ReasoningEffort.medium: 'Medium',
      ReasoningEffort.high: 'High',
    };
    for (final entry in labels.entries) {
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(entry.value).last);
      await tester.pumpAndSettle();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('reasoning_effort'), entry.key.name);
      expect(
        methodCalls
            .lastWhere(
              (call) => call.method == MethodChannelMethods.setReasoningEffort,
            )
            .arguments,
        entry.key.name,
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await pumpSettings(tester);
    expect(
      tester.widget<AppPopupSelect<ReasoningEffort>>(picker).value,
      ReasoningEffort.high,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('reasoning change reports native failure without saving', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(MethodChannelMethods.channelName),
          (call) async => throw PlatformException(code: 'unavailable'),
        );
    await tester.tap(find.byKey(const Key('apiProvider-reasoningPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('High').last);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('reasoning_effort'), isNull);
    expect(
      find.text('Could not save reasoning effort. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('renders the restructured AI Provider layout', (tester) async {
    setupSettings();
    await pumpSettings(tester);

    expect(find.byKey(const Key('apiProvider-modelPicker')), findsOneWidget);
    expect(find.byKey(const Key('apiProvider-speedPicker')), findsOneWidget);
    expect(find.text('Providers'), findsOneWidget);
    expect(find.text('Models'), findsOneWidget);
    expect(find.text('OpenRouter'), findsWidgets);
    expect(find.text('OpenAI'), findsWidgets);
    // The provider dropdown is gone: the model picker selects the provider.
    expect(find.byKey(const Key('apiProvider-providerSelector')), findsNothing);
  });

  testWidgets('defaults a clean install to OpenRouter and Gemini flash', (
    tester,
  ) async {
    setupSettings(provider: null, model: null);
    await pumpSettings(tester);

    final picker = modelPicker(tester);
    expect(picker.value, '${AppDefaults.apiProvider}::${AppDefaults.model}');
  });

  testWidgets('provider rows show key status inline', (tester) async {
    setupSettings(openAiKey: '');
    await pumpSettings(tester);

    expect(find.textContaining('API key set'), findsWidgets);
    expect(find.textContaining('No API key'), findsWidgets);
  });

  testWidgets('key button opens the per-provider Keychain modal', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    await tapRowAction(tester, const Key('apiProvider-keyButton-openrouter'));

    expect(find.byKey(const Key('apiProvider-keyDialogField')), findsOneWidget);
    expect(
      find.textContaining('stored locally in the macOS Keychain'),
      findsOneWidget,
    );
    // A saved key is never shown again: the field starts empty.
    expect(
      tester.widget<TextField>(find.byType(TextField).last).controller?.text,
      isEmpty,
    );
  });

  testWidgets('saving a key from the modal persists it', (tester) async {
    setupSettings(openRouterKey: '');
    await pumpSettings(tester);

    await tapRowAction(tester, const Key('apiProvider-keyButton-openrouter'));
    await tester.enterText(
      find.byKey(const Key('apiProvider-keyDialogField')),
      'sk-or-new-key',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveKey')));
    await tester.pumpAndSettle();

    expect(secureValues['openrouter'], 'sk-or-new-key');
  });

  testWidgets('shows the auth failure note for the selected provider', (
    tester,
  ) async {
    setupSettings();
    SharedPreferences.setMockInitialValues({
      'api_provider': 'openrouter',
      'openai_model': 'google/gemini-3-flash-preview',
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'americanEnglish',
      'provider_auth_failure_openrouter': jsonEncode({
        'provider': 'openrouter',
        'message': 'invalid_api_key',
        'occurredAt': DateTime.utc(2026).toIso8601String(),
      }),
    });
    await pumpSettings(tester);

    expect(find.textContaining('invalid_api_key'), findsOneWidget);

    // Fixing the key must clear the note; a stale banner would tell the user
    // their working key is still rejected.
    await tapRowAction(tester, const Key('apiProvider-keyButton-openrouter'));
    await tester.enterText(
      find.byKey(const Key('apiProvider-keyDialogField')),
      'sk-or-fixed',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveKey')));
    await tester.pumpAndSettle();

    expect(find.textContaining('invalid_api_key'), findsNothing);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('provider_auth_failure_openrouter'), isNull);
  });

  testWidgets('opening settings discovers Astra without switching from Sol', (
    tester,
  ) async {
    setupSettings(
      provider: 'openai',
      model: 'gpt-6.2-sol',
      customModels: [
        jsonEncode({'provider': 'openai', 'slug': 'gpt-6.2-sol'}),
      ],
    );
    await pumpSettings(
      tester,
      onRequest: (request) async => http.Response(
        '{"data":[{"id":"gpt-6.2-sol"},{"id":"gpt-6.3-astra"}]}',
        200,
      ),
    );
    const pickerKey = Key('apiProvider-modelPicker');
    final picker = modelPicker(tester);
    expect(picker.value, 'openai::gpt-6.2-sol');
    expect(
      picker.options.where((entry) => entry.label == 'gpt-6.2-sol'),
      hasLength(1),
    );
    expect(
      find.byKey(const Key('apiProvider-editModel-openai-gpt-6.2-sol')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(pickerKey));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-6.3-astra').last);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('openai_model'), 'gpt-6.3-astra');
    expect(prefs.getString('api_provider'), 'openai');
  });

  testWidgets('reopening AI Provider checks only stale catalogs', (
    tester,
  ) async {
    setupSettings();
    var now = DateTime.utc(2026, 12, 14);
    var requests = 0;
    Future<void> revisit() async {
      await tester.tap(find.byKey(const Key('settingsNav-permissions')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settingsNav-aiProvider')));
      await tester.pumpAndSettle();
    }

    await pumpSettings(
      tester,
      now: () => now,
      onRequest: (_) async {
        requests++;
        return http.Response('{"data":[{"id":"gpt-6-astra"}]}', 200);
      },
    );
    expect(requests, 1);
    now = now.add(const Duration(hours: 23));
    await revisit();
    expect(requests, 1);
    now = now.add(const Duration(hours: 1));
    await revisit();
    expect(requests, 2);
  });

  testWidgets('an older version leaves the picker after switching', (
    tester,
  ) async {
    setupSettings(provider: AppDefaults.openAiProvider, model: 'gpt-6-astra');
    await pumpSettings(
      tester,
      onRequest: (_) async => http.Response(
        '{"data":[{"id":"gpt-6.3-astra"},{"id":"gpt-6.2-astra"}]}',
        200,
      ),
    );
    expect(modelPicker(tester).value, 'openai::gpt-6-astra');
    await tester.tap(find.byKey(const Key('apiProvider-modelPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-6.3-astra').last);
    await tester.pumpAndSettle();
    expect(modelPicker(tester).value, 'openai::gpt-6.3-astra');
    expect(
      modelPicker(tester).options.map((option) => option.label),
      isNot(contains('gpt-6-astra')),
    );
  });

  testWidgets('hiding a retained version also removes its stale action', (
    tester,
  ) async {
    setupSettings(provider: AppDefaults.openAiProvider, model: 'gpt-6-astra');
    await pumpSettings(
      tester,
      onRequest: (_) async =>
          http.Response('{"data":[{"id":"gpt-6.3-astra"}]}', 200),
    );
    const eye = Key('apiProvider-visibility-openai-gpt-6-astra');
    await tapRowAction(tester, eye);
    expect(modelPicker(tester).value, 'openai::gpt-6.3-astra');
    expect(find.byKey(eye), findsNothing);
  });

  testWidgets('manual refresh updates each provider independently', (
    tester,
  ) async {
    setupSettings(provider: AppDefaults.openAiProvider, model: 'gpt-6-astra');
    secureValues[AppDefaults.anthropicProvider] = 'anthropic-key';
    var manual = false;
    final hosts = <String>[];
    await pumpSettings(
      tester,
      onRequest: (request) async {
        final host = request.url.host;
        if (manual) hosts.add(host);
        if (host == 'api.openai.com') {
          final id = manual ? 'gpt-6.3-astra' : 'gpt-6-astra';
          return http.Response('{"data":[{"id":"$id"}]}', 200);
        }
        if (manual) return http.Response('offline', 503);
        return http.Response(
          '{"data":[{"id":"claude-opus-5-6"}],"has_more":false}',
          200,
        );
      },
    );
    manual = true;
    await tapRowAction(tester, const Key('apiProvider-refreshModels'));
    expect(hosts, unorderedEquals(['api.openai.com', 'api.anthropic.com']));
    expect(
      find.text('Could not refresh models for Anthropic.'),
      findsOneWidget,
    );
    final picker = modelPicker(tester);
    expect(picker.value, 'openai::gpt-6-astra');
    expect(
      picker.options.map((entry) => entry.label),
      containsAll([
        'gpt-6.3-astra',
        'gpt-6-astra',
        'claude-opus-5-6',
      ]),
    );
    const slug = 'openai-gpt-6.3-astra';
    expect(find.byKey(const Key('apiProvider-editModel-$slug')), findsNothing);
    expect(
      find.byKey(const Key('apiProvider-deleteModel-$slug')),
      findsNothing,
    );
    await tapRowAction(tester, const Key('apiProvider-visibility-$slug'));
    expect(
      modelPicker(tester).options.map((entry) => entry.label),
      isNot(contains('gpt-6.3-astra')),
    );
  });

  for (final (provider, active, fallback, premium) in [
    (AppDefaults.openAiProvider, 'gpt-6.1-sol', 'gpt-6-luna', 'gpt-6.3-astra'),
    (
      AppDefaults.anthropicProvider,
      'claude-sonnet-5-5',
      'claude-haiku-5-5',
      'claude-opus-5-6',
    ),
  ]) {
    testWidgets(
      'hiding the active $provider version preserves bundled family priority',
      (tester) async {
        setupSettings(provider: provider, model: active, openAiKey: '');
        secureValues[provider] = 'test-key';
        await pumpSettings(
          tester,
          onRequest: (_) async => http.Response(
            '{"data":[{"id":"$premium"},{"id":"$active"},'
            '{"id":"$fallback"}],"has_more":false}',
            200,
          ),
        );
        expect(modelPicker(tester).value, '$provider::$active');
        expect(find.textContaining(' · From provider'), findsNWidgets(3));
        await tapRowAction(
          tester,
          Key('apiProvider-visibility-$provider-$active'),
        );
        expect(modelPicker(tester).value, '$provider::$fallback');
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('openai_model'), fallback);
      },
    );
  }

  testWidgets(
    'key save warns about a failed lookup and preserves the cached list',
    (tester) async {
      setupSettings();
      await pumpSettings(
        tester,
        onRequest: (request) async =>
            request.headers['Authorization'] == 'Bearer bad-key'
            ? http.Response('private provider message', 401)
            : http.Response('{"data":[{"id":"gpt-6.3-astra"}]}', 200),
      );
      await tapRowAction(tester, const Key('apiProvider-keyButton-openai'));
      await tester.enterText(
        find.byKey(const Key('apiProvider-keyDialogField')),
        'bad-key',
      );
      await tester.tap(find.byKey(const Key('apiProvider-saveKey')));
      await tester.pumpAndSettle();
      expect(secureValues[AppDefaults.openAiProvider], 'bad-key');
      expect(
        find.text('API key saved. Could not refresh models for OpenAI.'),
        findsOneWidget,
      );
      expect(
        modelPicker(tester).options.map((option) => option.label),
        contains('gpt-6.3-astra'),
      );
      final eye = tester.widget<IconButton>(
        find.byKey(const Key('apiProvider-visibility-openai-gpt-6.3-astra')),
      );
      expect(eye.onPressed, isNull);
      expect(eye.tooltip, 'Keep at least one model visible for this provider.');
    },
  );

  testWidgets('both provider failures share one localized warning', (
    tester,
  ) async {
    setupSettings();
    secureValues[AppDefaults.anthropicProvider] = 'anthropic-key';
    await pumpSettings(
      tester,
      locale: const Locale('ja'),
      onRequest: (_) async => http.Response('', 503),
    );
    await tapRowAction(tester, const Key('apiProvider-refreshModels'));
    expect(find.textContaining('OpenAI、Anthropic'), findsOneWidget);
  });

  testWidgets('saving a replacement key bypasses a fresh list', (tester) async {
    setupSettings();
    final keys = <String?>[];
    await pumpSettings(
      tester,
      onRequest: (request) async {
        keys.add(request.headers['Authorization']);
        final id = keys.length == 1 ? 'gpt-6-astra' : 'gpt-6.3-astra';
        return http.Response('{"data":[{"id":"$id"}]}', 200);
      },
    );
    await tapRowAction(tester, const Key('apiProvider-keyButton-openai'));
    await tester.enterText(
      find.byKey(const Key('apiProvider-keyDialogField')),
      'replacement-key',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveKey')));
    await tester.pumpAndSettle();
    expect(keys, ['Bearer openai-key', 'Bearer replacement-key']);
    expect(
      find.byKey(const Key('apiProvider-visibility-openai-gpt-6.3-astra')),
      findsOneWidget,
    );
  });

  testWidgets('manual refresh is disabled without a direct provider key', (
    tester,
  ) async {
    setupSettings(openAiKey: '');
    await pumpSettings(tester);
    final button = tester.widget<IconButton>(
      find.byKey(const Key('apiProvider-refreshModels')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('picking a model selects its provider and persists both', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('apiProvider-modelPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-6.1-terra').last);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_provider'), 'openai');
    expect(prefs.getString('openai_model'), 'gpt-6.1-terra');
  });

  testWidgets('picking a Claude model selects Anthropic and saves its key', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('apiProvider-modelPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('claude-haiku-5-5').last);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('api_provider'), AppDefaults.anthropicProvider);
    expect(prefs.getString('openai_model'), 'claude-haiku-5-5');
    expect(
      methodCalls
          .lastWhere((call) => call.method == MethodChannelMethods.setProvider)
          .arguments,
      AppDefaults.anthropicProvider,
    );

    await tapRowAction(
      tester,
      const Key('apiProvider-keyButton-anthropic-messages'),
    );
    await tester.enterText(
      find.byKey(const Key('apiProvider-keyDialogField')),
      'sk-ant-new',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveKey')));
    await tester.pumpAndSettle();

    final store = methodCalls.lastWhere(
      (call) => call.method == MethodChannelMethods.storeAnthropicApiKey,
    );
    expect(store.arguments, 'sk-ant-new');
    expect(secureValues[AppDefaults.anthropicProvider], 'sk-ant-new');
  });

  testWidgets('adds a custom provider without requiring a model', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    await openAddProviderDialog(tester);
    await tester.enterText(
      find.byKey(const Key('apiProvider-providerNameField')),
      'TokenGuard',
    );
    await tester.enterText(
      find.byKey(const Key('apiProvider-providerBaseUrlField')),
      'https://tokenguard.int.agrd.dev/api/v1',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveProvider')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(find.text('TokenGuard'), findsWidgets);
    expect(
      prefs.getStringList('llm_custom_providers')!.single,
      contains('"id":"tokenguard"'),
    );
  });

  testWidgets('provider validation errors surface inline in the dialog', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    await openAddProviderDialog(tester);
    await tester.enterText(
      find.byKey(const Key('apiProvider-providerBaseUrlField')),
      'https://tokenguard.int.agrd.dev/api/v1',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveProvider')));
    await tester.pumpAndSettle();

    expect(find.text('Provider name is required.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('apiProvider-providerNameField')),
      'TokenGuard',
    );
    await tester.enterText(
      find.byKey(const Key('apiProvider-providerBaseUrlField')),
      'not-a-url',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveProvider')));
    await tester.pumpAndSettle();

    expect(find.text('Base URL must be a valid HTTPS URL.'), findsOneWidget);
  });

  testWidgets('deleting a provider cascades to its models and the picker', (
    tester,
  ) async {
    setupSettings(
      provider: 'tokenguard',
      model: 'acme/custom-writer-1',
      customProviders: [
        jsonEncode({
          'id': 'tokenguard',
          'displayName': 'TokenGuard',
          'baseUrl': 'https://tokenguard.int.agrd.dev/api/v1',
          'isBuiltIn': false,
        }),
      ],
      customModels: [
        jsonEncode({
          'provider': 'tokenguard',
          'slug': 'acme/custom-writer-1',
          'isBuiltIn': false,
          'isHidden': false,
        }),
      ],
    );
    await pumpSettings(tester);

    await tapRowAction(
      tester,
      const Key('apiProvider-deleteProvider-tokenguard'),
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(find.text('TokenGuard'), findsNothing);
    expect(prefs.getStringList('llm_custom_models') ?? const [], isEmpty);
    // The picker re-points at a model that still exists.
    expect(prefs.getString('openai_model'), isNot('acme/custom-writer-1'));
    expect(prefs.getString('openai_model'), isNotEmpty);
  });

  testWidgets('adds a model through the shared dialog', (tester) async {
    setupSettings();
    await pumpSettings(tester);

    await openAddModelDialog(tester);
    await tester.enterText(
      find.byKey(const Key('apiProvider-modelDialogSlug')),
      'openai/gpt-test',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveModel')));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('llm_custom_models')!.single,
      contains('"slug":"openai/gpt-test"'),
    );
  });

  testWidgets('blocks a duplicate slug within the same provider', (
    tester,
  ) async {
    setupSettings(
      customModels: [
        jsonEncode({
          'provider': 'openrouter',
          'slug': 'acme/writer',
          'isBuiltIn': false,
          'isHidden': false,
        }),
      ],
    );
    await pumpSettings(tester);

    await openAddModelDialog(tester);
    await tester.enterText(
      find.byKey(const Key('apiProvider-modelDialogSlug')),
      'acme/writer',
    );
    await tester.tap(find.byKey(const Key('apiProvider-saveModel')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('apiProvider-modelDialogError')),
      findsOneWidget,
    );
  });

  testWidgets('deletes a custom model after confirmation', (tester) async {
    setupSettings(
      customModels: [
        jsonEncode({
          'provider': 'openrouter',
          'slug': 'acme/writer',
          'isBuiltIn': false,
          'isHidden': false,
        }),
      ],
    );
    await pumpSettings(tester);

    await tapRowAction(
      tester,
      const Key('apiProvider-deleteModel-openrouter-acme/writer'),
    );
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('llm_custom_models') ?? const [], isEmpty);
  });

  testWidgets('eye toggles picker visibility for a model', (tester) async {
    setupSettings();
    await pumpSettings(tester);

    await tapRowAction(
      tester,
      const Key('apiProvider-visibility-openai-gpt-6.1-terra'),
    );

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('llm_hidden_models'),
      contains('openai::gpt-6.1-terra'),
    );
  });

  testWidgets('keeps at least one model visible', (tester) async {
    // Every model hidden except the single remaining OpenRouter built-in.
    setupSettings(
      hiddenModels: const [
        'openai::gpt-6-luna',
        'openai::gpt-6.1-terra',
        'openai::gpt-6.1-sol',
        'openai::gpt-6-astra',
        'anthropic-messages::claude-haiku-5-5',
        'anthropic-messages::claude-sonnet-5-5',
        'anthropic-messages::claude-opus-5-5',
      ],
    );
    await pumpSettings(tester);

    // The control refuses up front rather than accepting the press and then
    // showing a toast: a disabled button is the discoverable form of "no".
    const eye = Key(
      'apiProvider-visibility-openrouter-google/gemini-3-flash-preview',
    );
    await tester.ensureVisible(find.byKey(eye));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(find.byKey(eye)).onPressed, isNull);
    expect(
      tester.widget<IconButton>(find.byKey(eye)).tooltip,
      'Keep at least one model visible for this provider.',
    );

    final prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getStringList('llm_hidden_models') ?? const [],
      isNot(contains('openrouter::google/gemini-3-flash-preview')),
    );
  });

  testWidgets('shows target language only in Language settings', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    expect(find.text('Target Language'), findsNothing);

    await tester.tap(find.byKey(const Key('settingsNav-language')));
    await tester.pumpAndSettle();

    expect(find.text('Target Language'), findsOneWidget);
  });

  group('stale persisted selection', () {
    // Regression: these three fallbacks ship in `_resolveSelection`, and the
    // suite lost their coverage when this screen was restructured. A stale
    // save must repair itself rather than leave the picker blank.
    testWidgets('falls back when the stored model is gone', (tester) async {
      setupSettings(model: 'removed/model');
      await pumpSettings(tester);

      final picker = modelPicker(tester);
      expect(picker.value, 'openrouter::google/gemini-3-flash-preview');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('openai_model'), 'google/gemini-3-flash-preview');
    });

    testWidgets('falls back when the stored model is hidden', (tester) async {
      // OpenRouter ships exactly one built-in model, so hiding it leaves that
      // provider with nothing visible and the fallback has to cross providers.
      setupSettings(
        hiddenModels: const ['openrouter::google/gemini-3-flash-preview'],
      );
      await pumpSettings(tester);

      final picker = modelPicker(tester);
      expect(picker.value, 'openai::gpt-6-luna');

      // The provider must travel with the model it fell back to.
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('api_provider'), 'openai');
      expect(prefs.getString('openai_model'), 'gpt-6-luna');
    });

    testWidgets('keeps the provider when the same provider still has one', (
      tester,
    ) async {
      setupSettings(
        provider: 'openai',
        model: 'gpt-6.1-terra',
        hiddenModels: const ['openai::gpt-6.1-terra'],
      );
      await pumpSettings(tester);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('api_provider'), 'openai');
      expect(prefs.getString('openai_model'), 'gpt-6-luna');
    });

    testWidgets('falls back when the stored provider is gone', (tester) async {
      setupSettings(provider: 'gone');
      await pumpSettings(tester);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('api_provider'), AppDefaults.apiProvider);
    });

    testWidgets('never persists a model from another provider', (
      tester,
    ) async {
      // `_resolveSelection` may cross providers to find a visible model; when
      // it does, the provider it writes must be that model's owner.
      setupSettings(provider: 'openai', model: 'removed/model');
      await pumpSettings(tester);

      final prefs = await SharedPreferences.getInstance();
      final provider = prefs.getString('api_provider')!;
      final model = prefs.getString('openai_model')!;
      final picker = modelPicker(tester);
      expect(picker.value, '$provider::$model');
    });
  });

  testWidgets('picking a model pushes the pair to the native side', (
    tester,
  ) async {
    setupSettings();
    await pumpSettings(tester);

    await tester.tap(find.byKey(const Key('apiProvider-modelPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-6.1-terra').last);
    await tester.pumpAndSettle();

    // Dropping either call leaves the native LLM path on the old provider
    // while prefs and the UI both look correct.
    final setProvider = methodCalls.lastWhere(
      (call) => call.method == MethodChannelMethods.setProvider,
    );
    final setModel = methodCalls.lastWhere(
      (call) => call.method == MethodChannelMethods.setModel,
    );
    expect(setProvider.arguments, 'openai');
    expect(setModel.arguments, 'gpt-6.1-terra');
  });

  testWidgets('picking an OpenAI model sends the requested speed', (
    tester,
  ) async {
    setupSettings(requestSpeed: 'ultrafast');
    await pumpSettings(tester);
    await tester.tap(find.byKey(const Key('apiProvider-modelPicker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('gpt-6-luna').last);
    await tester.pumpAndSettle();
    expect(
      methodCalls
          .lastWhere(
            (call) => call.method == MethodChannelMethods.setRequestSpeed,
          )
          .arguments,
      'ultrafast',
    );
  });

  group('edit paths', () {
    const tokenGuard =
        '{"id":"tokenguard","displayName":"TokenGuard",'
        '"baseUrl":"https://tokenguard.int.agrd.dev/api/v1"}';

    testWidgets('editing a provider pre-fills and saves the new name', (
      tester,
    ) async {
      setupSettings(customProviders: const [tokenGuard]);
      await pumpSettings(tester);

      await tapRowAction(
        tester,
        const Key('apiProvider-editProvider-tokenguard'),
      );

      final nameField = tester.widget<TextField>(
        find.descendant(
          of: find.byKey(const Key('apiProvider-providerNameField')),
          matching: find.byType(TextField),
        ),
      );
      expect(nameField.controller?.text, 'TokenGuard');

      await tester.enterText(
        find.byKey(const Key('apiProvider-providerNameField')),
        'TokenGuard EU',
      );
      await tester.tap(find.byKey(const Key('apiProvider-saveProvider')));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList('llm_custom_providers')!.single,
        contains('TokenGuard EU'),
      );
    });

    testWidgets('renaming the selected model keeps the picker valid', (
      tester,
    ) async {
      setupSettings(
        provider: 'tokenguard',
        model: 'acme/writer',
        customProviders: const [tokenGuard],
        customModels: const [
          '{"provider":"tokenguard","slug":"acme/writer"}',
        ],
      );
      await pumpSettings(tester);

      await tapRowAction(
        tester,
        const Key('apiProvider-editModel-tokenguard-acme/writer'),
      );
      await tester.enterText(
        find.byKey(const Key('apiProvider-modelDialogSlug')),
        'acme/writer-v2',
      );
      await tester.tap(find.byKey(const Key('apiProvider-saveModel')));
      await tester.pumpAndSettle();

      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getStringList('llm_custom_models')!.single,
        contains('"slug":"acme/writer-v2"'),
      );
      // The picker must still point at something that exists.
      expect(prefs.getString('openai_model'), 'acme/writer-v2');
      final picker = modelPicker(tester);
      expect(picker.value, 'tokenguard::acme/writer-v2');
    });
  });
}
