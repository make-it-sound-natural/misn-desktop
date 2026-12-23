import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/screens/settings_screen.dart';
import 'package:make_it_sound_natural/services/model_discovery.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../services/native_side_stub.dart';
import '../../../widgets/control_harness.dart';

const openRouter = 'openrouter';
const openAi = 'openai';
const anthropic = 'anthropic-messages';

/// A provider that the user has added.
const gateway = 'gateway';

/// Its only model.
const llama = 'llama-4';

/// What native answers when macOS does not hand out the keys.
final lockedKeychain = PlatformException(code: 'KEYCHAIN_ERROR');

/// The settings of a user who rewrites with the [model] of [provider], and who
/// has added the [gateway] as [name] with the model [slug].
void usePreferences({
  String provider = gateway,
  String model = llama,
  String name = 'Gateway',
  String slug = llama,
  Map<String, Object> more = const {},
}) => SharedPreferences.setMockInitialValues({
  'api_provider': provider,
  'openai_model': model,
  'llm_custom_providers': [
    jsonEncode({
      'id': gateway,
      'displayName': name,
      'baseUrl': 'https://llm.example.com/v1',
    }),
  ],
  'llm_custom_models': [
    jsonEncode({'provider': gateway, 'slug': slug}),
  ],
  ...more,
});

/// What is saved under [key].
Future<Object?> saved(String key) async =>
    (await SharedPreferences.getInstance()).get(key);

/// How the app saves that [provider] has refused its key.
String refusalOf(String provider, {String message = 'No auth'}) => jsonEncode({
  'provider': provider,
  'message': message,
  'occurredAt': '2026-01-01T00:00:00Z',
});

/// The answer of a provider that has the models [ids].
http.Response modelList(List<String> ids) => http.Response(
  jsonEncode({
    'data': [
      for (final id in ids) {'id': id},
    ],
    'has_more': false,
  }),
  200,
);

/// The Keychain and the servers. All providers have a key but OpenRouter, and
/// no server can be reached.
class ProviderWorld {
  ProviderWorld() {
    native.answers.addAll({
      MethodChannelMethods.getStoredApiKey: () => 'openai-key',
      MethodChannelMethods.getStoredAnthropicApiKey: () => 'anthropic-key',
      MethodChannelMethods.getStoredOpenRouterApiKey: () => '',
      MethodChannelMethods.getStoredCustomProviderApiKey: () => 'gateway-key',
    });
    addTearDown(discovery.dispose);
  }

  /// Answers the calls of the app.
  final native = NativeSideStub();

  /// Answers whoever asks for a list of models.
  Future<http.Response> Function(http.Request request) respond = (_) async =>
      http.Response('offline', 503);

  late final discovery = ModelDiscovery(
    createClient: () => MockClient((request) => respond(request)),
  );

  /// Opens the settings, which begin with the page AI provider.
  Future<void> open(
    WidgetTester tester, {
    Size window = const Size(1180, 720),
    Locale locale = const Locale('en'),
    double menuFontSize = 14,
    bool reducesMotion = false,
  }) async {
    addTearDown(dismissAppToast);
    await pumpControl(
      tester,
      SizedBox.expand(
        child: ModelDiscoveryScope(
          discovery: discovery,
          child: const SettingsScreen(),
        ),
      ),
      window: window,
      locale: locale,
      menuFontSize: menuFontSize,
      reducesMotion: reducesMotion,
    );
    await tester.pumpAndSettle();
  }
}

/// The part of the page AI provider with the key `apiProvider-[name]`.
Finder part(String name) => find.byKey(Key('apiProvider-$name'));

/// Scrolls to the button [name] and clicks it.
Future<void> press(WidgetTester tester, String name) async {
  await tester.ensureVisible(part(name));
  await tester.pumpAndSettle();
  await tester.tap(part(name));
  await tester.pumpAndSettle();
}
