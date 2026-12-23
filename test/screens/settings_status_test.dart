import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/settings/settings_status.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(MethodChannelMethods.channelName);
  late SettingsStatus status;
  late bool isTrusted;
  late Future<String> Function() readKey;

  setUp(() {
    isTrusted = true;
    readKey = () async => 'key';
    SharedPreferences.setMockInitialValues({
      'api_provider': 'openrouter',
      'openai_model': 'acme/writer',
      'llm_custom_models': ['{"provider":"openrouter","slug":"acme/writer"}'],
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          return switch (call.method) {
            MethodChannelMethods.checkAccessibilityPermissions => isTrusted,
            MethodChannelMethods.getStoredOpenRouterApiKey => await readKey(),
            _ => null,
          };
        });
    status = SettingsStatus();
    addTearDown(status.dispose);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  });

  Future<void> save(String key, Object value) async {
    final prefs = await SharedPreferences.getInstance();
    await (value is bool
        ? prefs.setBool(key, value)
        : prefs.setString(key, value as String));
  }

  test('a ready provider has no problem', () async {
    await status.refresh();

    expect(status.aiProviderProblem, isNull);
    expect(status.isScreenshotWaiting, isFalse);
    expect(status.hasAccess, isTrue);
  });

  test('a missing key is a problem of the provider', () async {
    readKey = () async => '';
    await status.refresh();

    expect(status.aiProviderProblem, AiProviderProblem.keyMissing);
  });

  test('a locked keychain is not a missing key', () async {
    readKey = () async => throw PlatformException(code: 'KEYCHAIN_ERROR');
    await status.refresh();

    expect(status.aiProviderProblem, AiProviderProblem.keychainLocked);
  });

  test('a model that is not listed counts as missing', () async {
    await save('openai_model', 'acme/gone');
    await status.refresh();

    expect(status.aiProviderProblem, AiProviderProblem.modelMissing);
  });

  test('a rejected key comes before everything else', () async {
    await save(
      'provider_auth_failure_openrouter',
      jsonEncode({
        'provider': 'openrouter',
        'message': 'No auth',
        'occurredAt': '2026-01-01T00:00:00Z',
      }),
    );
    await status.refresh();

    expect(status.aiProviderProblem, AiProviderProblem.keyRejected);
  });

  test('hears of a refused key while the settings are open', () async {
    await status.refresh();
    final problems = <AiProviderProblem?>[];
    status.addListener(() => problems.add(status.aiProviderProblem));

    await SettingsService().recordProviderAuthFailure(
      provider: 'openrouter',
      message: 'No auth',
    );
    await pumpEventQueue();
    await SettingsService().clearProviderAuthFailure('openrouter');
    await pumpEventQueue();

    expect(problems, [AiProviderProblem.keyRejected, null]);
  });

  test('knows a waiting screenshot mode and the default style', () async {
    await save('pending_screenshot_context_mode', 'fullScreen');
    await save('default_variant', 'Formal');
    await status.refresh();

    expect(status.isScreenshotWaiting, isTrue);
    expect(status.defaultVariant, CorrectionVariantKind.formal);
  });

  testWidgets('notices by itself that the access has been given', (
    tester,
  ) async {
    isTrusted = false;
    await status.refresh();
    expect(status.hasAccess, isFalse);

    var changes = 0;
    status.addListener(() => changes++);
    await tester.pump(SettingsStatus.accessInterval);
    expect(changes, 0);

    isTrusted = true;
    await tester.pump(SettingsStatus.accessInterval);
    await tester.pump();
    expect(status.hasAccess, isTrue);
    expect(changes, 1);
  });
}
