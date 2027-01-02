import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/services/model_catalog_service.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('SettingsService', () {
    const channel = MethodChannel(MethodChannelMethods.channelName);

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('preserves legacy provider before migration', () async {
      for (final seed in [
        {'onboarding_completed': true},
        {'api_provider': 'openrouter'},
        {'openai_model': 'old'},
        {'target_profile_selection_confirmed': true},
        {'settings_schema_version': 5, 'openrouter_api_key': 'legacy'},
      ]) {
        SharedPreferences.setMockInitialValues(seed);
        expect(
          await SettingsService().initialProcessingMode(),
          ProcessingMode.byok,
        );
      }
    });

    test('keeps a fresh install undecided across onboarding', () async {
      SharedPreferences.setMockInitialValues({'openrouter_api_key': 'old'});
      final settings = SettingsService();
      expect(await settings.initialProcessingMode(), ProcessingMode.undecided);
      await settings.migrateIfNeeded();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_completed', true);
      expect(
        await SettingsService().initialProcessingMode(),
        ProcessingMode.undecided,
      );
      expect(prefs.containsKey('api_provider'), isFalse);
      expect(prefs.containsKey('openai_model'), isFalse);
    });

    test('retries migration after locked keychain', () async {
      SharedPreferences.setMockInitialValues({'settings_schema_version': 3});
      var locked = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (locked) throw PlatformException(code: 'KEYCHAIN_ERROR');
            return 'router-key';
          });
      final settings = SettingsService();
      await expectLater(
        settings.initialProcessingMode(),
        throwsA(isA<PlatformException>()),
      );
      locked = false;
      expect(await settings.initialProcessingMode(), ProcessingMode.byok);
    });

    group('OpenRouter upgrade', () {
      const provider = AppDefaults.openRouterProvider;
      const preview = 'google/gemini-3-flash-preview';
      const catalog = ModelCatalogService();
      final settings = SettingsService();

      for (final field in ['api_provider', 'openai_model']) {
        test('restores the preview with only $field saved', () async {
          SharedPreferences.setMockInitialValues({
            'settings_schema_version': 3,
            field: field == 'api_provider' ? provider : preview,
          });
          await settings.migrateIfNeeded();
          expect(await settings.activeSelection(), (
            provider: provider,
            model: preview,
          ));
          expect(await catalog.customSlugs(provider), {preview});
        });
      }

      test(
        'restores an implicit provider for a saved custom OpenRouter model',
        () async {
          SharedPreferences.setMockInitialValues({
            'settings_schema_version': 1,
            'openai_model': 'acme/writer',
            'llm_custom_models': [
              '{"provider":"openrouter","slug":"acme/writer"}',
            ],
          });
          await settings.migrateIfNeeded();
          expect(await settings.activeSelection(), (
            provider: provider,
            model: 'acme/writer',
          ));
          expect(await catalog.customSlugs(provider), {'acme/writer'});
        },
      );

      test('does not infer a provider from an unrelated model alone', () async {
        SharedPreferences.setMockInitialValues({
          'settings_schema_version': 3,
          'openai_model': 'gpt-6-luna',
          'openrouter_api_key': 'key',
        });
        await settings.migrateIfNeeded();
        expect(await settings.getProvider(), isEmpty);
        expect(await catalog.allModels(provider), isEmpty);
      });

      test(
        'a key added during a deferred upgrade does not select Gemini',
        () async {
          SharedPreferences.setMockInitialValues({
            'settings_schema_version': 3,
          });
          String? saved;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, (call) async {
                if (call.method == MethodChannelMethods.storeOpenRouterApiKey) {
                  saved = call.arguments as String;
                  return null;
                }
                if (saved == null) {
                  throw PlatformException(code: 'KEYCHAIN_ERROR');
                }
                return saved;
              });
          await settings.migrateIfNeeded();
          await settings.setOpenRouterApiKey('new-key');
          await settings.migrateIfNeeded();
          expect(await settings.hasApiKey(provider), isTrue);
          expect(await settings.getProvider(), isEmpty);
          expect(await settings.getModel(), isEmpty);
          expect(await catalog.allModels(provider), isEmpty);
        },
      );

      for (final explicit in [true, false]) {
        test(
          'preserves a ${explicit ? "saved" : "key-only"} selection once',
          () async {
            SharedPreferences.setMockInitialValues({
              'settings_schema_version': 3,
              if (explicit) 'api_provider': provider,
              if (explicit) 'openai_model': preview,
              'openrouter_api_key': 'router-key',
              'llm_custom_models': [
                '{"provider":"openrouter","slug":"other/model"}',
              ],
            });
            await settings.migrateIfNeeded();
            expect(await settings.getProvider(), provider);
            expect(await settings.getModel(), preview);
            expect(await settings.hasReadyActiveProviderForRewrite(), isTrue);
            expect(await catalog.customSlugs(provider), {
              'other/model',
              preview,
            });
            await catalog.deleteCustomModel(provider: provider, slug: preview);
            await settings.migrateIfNeeded();
            expect(await catalog.customSlugs(provider), {'other/model'});
            expect(await settings.hasReadyActiveProviderForRewrite(), isFalse);
          },
        );
      }

      test(
        'retries a key-only upgrade after Keychain access returns',
        () async {
          SharedPreferences.setMockInitialValues({
            'settings_schema_version': 3,
          });
          var locked = true;
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, (call) async {
                if (locked) throw PlatformException(code: 'KEYCHAIN_ERROR');
                return 'router-key';
              });
          await settings.migrateIfNeeded();
          expect(await settings.getProvider(), isEmpty);
          locked = false;
          await settings.migrateIfNeeded();
          expect(await settings.getProvider(), provider);
          expect(await settings.getModel(), preview);
        },
      );

      test('leaves a new install unconfigured even with a saved key', () async {
        SharedPreferences.setMockInitialValues({'openrouter_api_key': 'key'});
        await settings.migrateIfNeeded();
        expect(await settings.getProvider(), isEmpty);
        expect(await settings.getModel(), isEmpty);
        expect(await catalog.allModels(provider), isEmpty);
        expect(await settings.hasReadyActiveProviderForRewrite(), isFalse);
      });

      test(
        'drops the hidden preview and keeps an unrelated selection',
        () async {
          SharedPreferences.setMockInitialValues({
            'settings_schema_version': 3,
            'api_provider': 'openai',
            'openai_model': 'gpt-6-luna',
            'llm_hidden_models': ['openrouter::$preview', 'openrouter::other'],
          });
          await settings.migrateIfNeeded();
          expect(await catalog.allModels(provider), isEmpty);
          expect(await catalog.hiddenSlugs(provider), {'other'});
          expect(await settings.getProvider(), 'openai');
          expect(await settings.getModel(), 'gpt-6-luna');
        },
      );
    });

    test('a saved style that nobody knows is the default one', () async {
      SharedPreferences.setMockInitialValues({'default_variant': 'Poetic'});
      expect(await SettingsService().getDefaultVariant(), AppDefaults.variant);

      SharedPreferences.setMockInitialValues({'default_variant': 'Formal'});
      expect(
        await SettingsService().getDefaultVariant(),
        CorrectionVariantKind.formal,
      );
    });

    test('uses centralized default settings when values are absent', () async {
      final service = SettingsService();

      expect(await service.getProvider(), AppDefaults.apiProvider);
      expect(await service.getModel(), AppDefaults.model);
      expect(await service.getRequestSpeed(), AppDefaults.requestSpeed);
      expect(await service.getDefaultVariant(), AppDefaults.variant);
      expect(await service.getShortcut(), AppDefaults.correctionShortcut);
      expect(await service.getReplaceShortcut(), AppDefaults.replaceShortcut);
      expect(await service.getAppendShortcut(), AppDefaults.appendShortcut);
      expect(
        await service.getScreenshotContextMode(),
        AppDefaults.screenshotContextMode,
      );
      expect(
        await service.getAccessibilityContextMode(),
        AccessibilityContextMode.off,
      );
      expect(
        await service.getAppearancePreferences(),
        const AppearancePreferences.defaults(),
      );
    });

    test(
      'reasoning defaults safely for absent and unknown saved values',
      () async {
        final service = SettingsService();
        expect(await service.getReasoningEffort(), AppDefaults.reasoningEffort);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('reasoning_effort', 'retired-level');
        expect(await service.getReasoningEffort(), AppDefaults.reasoningEffort);
      },
    );

    test('restores every reasoning level from persisted settings', () async {
      for (final effort in ReasoningEffort.values) {
        await SettingsService().setReasoningEffort(effort);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('reasoning_effort'), effort.name);
        expect(await SettingsService().getReasoningEffort(), effort);
      }
    });

    test('falls back to standard for an unknown request speed', () async {
      SharedPreferences.setMockInitialValues({'request_speed': 'retired-tier'});

      expect(await SettingsService().getRequestSpeed(), RequestSpeed.standard);
    });

    test('persists every request speed', () async {
      final service = SettingsService();
      for (final speed in RequestSpeed.values) {
        await service.setRequestSpeed(speed);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('request_speed'), speed.name);
        expect(await service.getRequestSpeed(), speed);
      }
    });

    test('persists appearance preferences in one versioned object', () async {
      final service = SettingsService();
      const preferences = AppearancePreferences(
        schemaVersion: AppDefaults.appearanceSchemaVersion,
        themeMode: AppearanceThemeMode.dark,
        menuFontSize: 16,
        editorFontSize: 18,
      );

      await service.setAppearancePreferences(preferences);

      final prefs = await SharedPreferences.getInstance();
      final rawValue = prefs.getString(AppDefaults.appearancePreferencesKey);
      expect(rawValue, isNotNull);
      expect(
        jsonDecode(rawValue!) as Map<String, Object?>,
        preferences.toJson(),
      );
      expect(await service.getAppearancePreferences(), preferences);
    });

    test('falls back for invalid appearance json', () async {
      SharedPreferences.setMockInitialValues({
        AppDefaults.appearancePreferencesKey: jsonEncode({
          AppearancePreferences.schemaVersionField:
              AppDefaults.appearanceSchemaVersion,
          AppearancePreferences.themeModeField: 'future',
        }),
      });
      final service = SettingsService();

      expect(
        await service.getAppearancePreferences(),
        const AppearancePreferences.defaults(),
      );
    });

    test('resets shortcuts to defaults', () async {
      SharedPreferences.setMockInitialValues({
        'app_shortcut': 'cmd+shift+a',
        'app_shortcut_replace': 'cmd+shift+b',
        'app_shortcut_append': 'cmd+shift+c',
      });
      final service = SettingsService();

      await service.resetShortcutsToDefaults();

      expect(await service.getShortcut(), AppDefaults.correctionShortcut);
      expect(
        await service.getReplaceShortcut(),
        AppDefaults.replaceShortcut,
      );
      expect(await service.getAppendShortcut(), AppDefaults.appendShortcut);
    });

    test('falls back to off for unknown screenshot context mode', () async {
      SharedPreferences.setMockInitialValues({
        'screenshot_context_mode': 'futureMode',
      });
      final service = SettingsService();

      expect(
        await service.getScreenshotContextMode(),
        AppDefaults.screenshotContextMode,
      );
    });

    test('persists screenshot context mode', () async {
      final service = SettingsService();

      await service.setScreenshotContextMode(
        ScreenshotContextMode.activeApplication,
      );

      expect(
        await service.getScreenshotContextMode(),
        ScreenshotContextMode.activeApplication,
      );
    });

    test(
      'returns null when pending screenshot context is absent or off',
      () async {
        final service = SettingsService();

        expect(await service.getPendingScreenshotContextMode(), isNull);

        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('pending_screenshot_context_mode', 'off');

        expect(await service.getPendingScreenshotContextMode(), isNull);
      },
    );

    test('persists and clears pending screenshot context mode', () async {
      final service = SettingsService();

      await service.setPendingScreenshotContextMode(
        ScreenshotContextMode.fullScreen,
      );

      expect(
        await service.getPendingScreenshotContextMode(),
        ScreenshotContextMode.fullScreen,
      );

      await service.clearPendingScreenshotContextMode();

      expect(await service.getPendingScreenshotContextMode(), isNull);
    });

    test('ignores unknown pending screenshot context mode', () async {
      SharedPreferences.setMockInitialValues({
        'pending_screenshot_context_mode': 'futureMode',
      });
      final service = SettingsService();

      expect(await service.getPendingScreenshotContextMode(), isNull);
    });

    test('persists accessibility context mode', () async {
      final service = SettingsService();

      await service.setAccessibilityContextMode(
        AccessibilityContextMode.fieldAndNearby,
      );

      expect(
        await service.getAccessibilityContextMode(),
        AccessibilityContextMode.fieldAndNearby,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('accessibility_context_mode'), 'fieldAndNearby');
    });

    test('falls back to off for unknown accessibility context mode', () async {
      SharedPreferences.setMockInitialValues({
        'accessibility_context_mode': 'futureMode',
      });
      final service = SettingsService();

      expect(
        await service.getAccessibilityContextMode(),
        AccessibilityContextMode.off,
      );
    });

    group('accessibility context migration (v1 -> v2)', () {
      Future<AccessibilityContextMode> migrate(
        Map<String, Object> stored,
      ) async {
        SharedPreferences.setMockInitialValues(stored);
        final service = SettingsService();
        await service.migrateIfNeeded();
        return service.getAccessibilityContextMode();
      }

      test('fresh install starts with field text only', () async {
        expect(await migrate({}), AccessibilityContextMode.field);

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt('settings_schema_version'), 5);
      });

      test('upgrade with screenshot off gets field', () async {
        final mode = await migrate({
          'settings_schema_version': 1,
          'screenshot_context_mode': 'off',
        });

        expect(mode, AccessibilityContextMode.field);
      });

      test('upgrade with screenshot on gets field and nearby', () async {
        for (final screenshotMode in ['activeApplication', 'fullScreen']) {
          final mode = await migrate({
            'settings_schema_version': 1,
            'screenshot_context_mode': screenshotMode,
          });

          expect(mode, AccessibilityContextMode.fieldAndNearby);
        }
      });

      test('upgrade with pending screenshot gets field and nearby', () async {
        final mode = await migrate({
          'settings_schema_version': 1,
          'screenshot_context_mode': 'off',
          'pending_screenshot_context_mode': 'fullScreen',
        });

        expect(mode, AccessibilityContextMode.fieldAndNearby);
      });

      test('unknown screenshot values count as off', () async {
        final mode = await migrate({
          'settings_schema_version': 1,
          'screenshot_context_mode': 'futureMode',
          'pending_screenshot_context_mode': 'futureMode',
        });

        expect(mode, AccessibilityContextMode.field);
      });

      test('keeps a mode that is already stored', () async {
        final mode = await migrate({
          'settings_schema_version': 1,
          'screenshot_context_mode': 'fullScreen',
          'accessibility_context_mode': 'off',
        });

        expect(mode, AccessibilityContextMode.off);
      });

      test('keeps an unknown stored mode as off at read time', () async {
        final mode = await migrate({
          'settings_schema_version': 1,
          'screenshot_context_mode': 'fullScreen',
          'accessibility_context_mode': 'futureMode',
        });

        expect(mode, AccessibilityContextMode.off);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('accessibility_context_mode'), 'futureMode');
      });

      test('does not run again once the schema is at v2', () async {
        final mode = await migrate({
          'settings_schema_version': 2,
          'screenshot_context_mode': 'fullScreen',
        });

        expect(mode, AccessibilityContextMode.off);
      });
    });

    group('request speed migration (v2 -> v3)', () {
      Future<RequestSpeed> migrate(Map<String, Object> stored) async {
        SharedPreferences.setMockInitialValues(stored);
        final service = SettingsService();
        await service.migrateIfNeeded();
        return service.getRequestSpeed();
      }

      test('an OpenAI install keeps the fast tier it always had', () async {
        for (final stored in <Map<String, Object>>[
          {
            'settings_schema_version': 2,
            'api_provider': AppDefaults.openAiProvider,
          },
          {'api_provider': AppDefaults.openAiProvider},
        ]) {
          expect(await migrate(stored), RequestSpeed.fast, reason: '$stored');
        }
      });

      test('other providers and fresh installs start at standard', () async {
        for (final stored in <Map<String, Object>>[
          {},
          {
            'settings_schema_version': 2,
            'api_provider': AppDefaults.anthropicProvider,
          },
          {'settings_schema_version': 2},
        ]) {
          expect(
            await migrate(stored),
            RequestSpeed.standard,
            reason: '$stored',
          );
        }
      });

      test('keeps a speed that is already stored', () async {
        expect(
          await migrate({
            'settings_schema_version': 2,
            'api_provider': AppDefaults.openAiProvider,
            'request_speed': 'ultrafast',
          }),
          RequestSpeed.ultrafast,
        );
      });

      test('does not run again once the schema is at v3', () async {
        expect(
          await migrate({
            'settings_schema_version': 3,
            'api_provider': AppDefaults.openAiProvider,
          }),
          RequestSpeed.standard,
        );
      });
    });

    test('forgets the height of the old source field', () async {
      SharedPreferences.setMockInitialValues({
        'settings_schema_version': 4,
        'rewrite_source_editor_share': 0.4,
        'rewrite_source_field_share': 0.3,
      });

      await SettingsService().migrateIfNeeded();

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey('rewrite_source_editor_share'), isFalse);
      expect(prefs.getDouble('rewrite_source_field_share'), 0.3);
    });

    test('migrates legacy OpenAI API key to secure storage', () async {
      SharedPreferences.setMockInitialValues({
        'openai_api_key': 'legacy-openai-key',
      });
      final secureValues = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.getStoredApiKey:
                return secureValues['openai'];
              case MethodChannelMethods.storeApiKey:
                secureValues['openai'] = call.arguments as String;
                return null;
            }
            throw MissingPluginException();
          });

      final service = SettingsService();

      expect(await service.getApiKey(), 'legacy-openai-key');
      expect(secureValues['openai'], 'legacy-openai-key');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('openai_api_key'), isNull);
    });

    test('stores OpenRouter API key outside shared preferences', () async {
      final secureValues = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.storeOpenRouterApiKey:
                secureValues['openrouter'] = call.arguments as String;
                return null;
            }
            throw MissingPluginException();
          });

      final service = SettingsService();
      await service.setOpenRouterApiKey('  openrouter-key  ');

      expect(secureValues['openrouter'], 'openrouter-key');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('openrouter_api_key'), isNull);
    });

    test('stores and reads Anthropic API key through the channel', () async {
      final secureValues = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.storeAnthropicApiKey:
                secureValues['anthropic'] = call.arguments as String;
                return null;
              case MethodChannelMethods.getStoredAnthropicApiKey:
                return secureValues['anthropic'];
            }
            throw MissingPluginException();
          });
      final service = SettingsService();
      await service.recordProviderAuthFailure(
        provider: AppDefaults.anthropicProvider,
        message: 'Invalid API key. Check settings.',
      );

      await service.setAnthropicApiKey('  ant-key  ');

      expect(secureValues['anthropic'], 'ant-key');
      expect(await service.getAnthropicApiKey(), 'ant-key');
      expect(
        await service.getProviderAuthFailure(AppDefaults.anthropicProvider),
        isNull,
      );
    });

    test('keeps Anthropic API key out of shared preferences', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            throw MissingPluginException();
          });
      final service = SettingsService();

      await service.setAnthropicApiKey('ant-key');

      expect(await service.getAnthropicApiKey(), '');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), isEmpty);
    });

    test('checks Anthropic key and ignores whitespace', () async {
      var storedKey = 'ant-key';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == MethodChannelMethods.getStoredAnthropicApiKey) {
              return storedKey;
            }
            throw MissingPluginException();
          });
      final service = SettingsService();

      expect(await service.hasApiKey(AppDefaults.anthropicProvider), isTrue);

      storedKey = '  ';
      expect(await service.hasApiKey(AppDefaults.anthropicProvider), isFalse);
    });

    test('checks each provider against its own key', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            return switch (call.method) {
              MethodChannelMethods.getStoredAnthropicApiKey => 'ant-key',
              MethodChannelMethods.getStoredCustomProviderApiKey => '',
              _ => throw MissingPluginException(),
            };
          });
      final service = SettingsService();

      expect(await service.hasApiKey(AppDefaults.anthropicProvider), isTrue);
      expect(await service.hasApiKey(AppDefaults.openAiProvider), isFalse);
      expect(await service.hasApiKey('custom-endpoint'), isFalse);
    });

    test('stores custom provider API key outside shared preferences', () async {
      final secureValues = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.storeCustomProviderApiKey:
                final args = Map<String, Object?>.from(call.arguments! as Map);
                secureValues[args['provider']! as String] =
                    args['apiKey']! as String;
                return null;
              case MethodChannelMethods.getStoredCustomProviderApiKey:
                final args = Map<String, Object?>.from(call.arguments! as Map);
                return secureValues[args['provider']! as String] ?? '';
            }
            throw MissingPluginException();
          });

      final service = SettingsService();
      await service.setCustomProviderApiKey('tokenguard', '  secret-key  ');

      expect(await service.getCustomProviderApiKey('tokenguard'), 'secret-key');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('custom_provider_api_key_tokenguard'), isNull);
    });

    test('trims OpenAI API key before secure storage', () async {
      final secureValues = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.storeApiKey:
                secureValues['openai'] = call.arguments as String;
                return null;
              case MethodChannelMethods.getStoredApiKey:
                return secureValues['openai'];
            }
            throw MissingPluginException();
          });

      final service = SettingsService();
      await service.setApiKey('  openai-key  ');

      expect(secureValues['openai'], 'openai-key');
      expect(await service.getApiKey(), 'openai-key');
    });

    test('checks the legacy OpenAI key', () async {
      SharedPreferences.setMockInitialValues({
        'openai_api_key': 'openai-key',
        'openrouter_api_key': '',
      });
      final service = SettingsService();

      expect(await service.hasApiKey(AppDefaults.openAiProvider), isTrue);
    });

    test('checks the legacy OpenRouter key', () async {
      SharedPreferences.setMockInitialValues({
        'openai_api_key': '',
        'openrouter_api_key': 'openrouter-key',
      });
      final service = SettingsService();

      expect(await service.hasApiKey(AppDefaults.openRouterProvider), isTrue);
    });

    test('treats a whitespace-only OpenRouter key as missing', () async {
      SharedPreferences.setMockInitialValues({
        'openai_api_key': 'openai-key',
        'openrouter_api_key': '   ',
      });
      final service = SettingsService();

      expect(await service.hasApiKey(AppDefaults.openRouterProvider), isFalse);
    });

    test('checks the custom provider key', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method ==
                MethodChannelMethods.getStoredCustomProviderApiKey) {
              return 'custom-key';
            }
            throw MissingPluginException();
          });
      final service = SettingsService();

      expect(await service.hasApiKey('tokenguard'), isTrue);
    });

    test(
      'requires visible model for active custom provider readiness',
      () async {
        SharedPreferences.setMockInitialValues({
          'api_provider': 'tokenguard',
          'llm_custom_providers': [
            jsonEncode({
              'id': 'tokenguard',
              'displayName': 'TokenGuard',
              'baseUrl': 'https://tokenguard.int.agrd.dev/api/v1',
              'isBuiltIn': false,
            }),
          ],
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method ==
                  MethodChannelMethods.getStoredCustomProviderApiKey) {
                return 'custom-key';
              }
              throw MissingPluginException();
            });
        final service = SettingsService();

        expect(await service.hasReadyActiveProviderForRewrite(), isFalse);
      },
    );

    test(
      'accepts custom provider readiness with key and visible model',
      () async {
        SharedPreferences.setMockInitialValues({
          'api_provider': 'tokenguard',
          'openai_model': 'kimi-k2.6',
          'llm_custom_models': [
            jsonEncode({
              'provider': 'tokenguard',
              'slug': 'kimi-k2.6',
              'isBuiltIn': false,
              'isHidden': false,
            }),
          ],
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method ==
                  MethodChannelMethods.getStoredCustomProviderApiKey) {
                return 'custom-key';
              }
              throw MissingPluginException();
            });
        final service = SettingsService();

        expect(await service.hasReadyActiveProviderForRewrite(), isTrue);
      },
    );

    test('records provider auth failure without storing the API key', () async {
      final service = SettingsService();

      await service.recordProviderAuthFailure(
        provider: AppDefaults.openRouterProvider,
        message: 'Invalid API key. Check settings.',
      );

      final failure = await service.getProviderAuthFailure(
        AppDefaults.openRouterProvider,
      );
      expect(failure?.provider, AppDefaults.openRouterProvider);
      expect(failure?.message, 'Invalid API key. Check settings.');
      expect(await service.getProviderAuthFailure('openai'), isNull);
    });

    test('changing provider key clears matching auth failure', () async {
      final service = SettingsService();
      await service.recordProviderAuthFailure(
        provider: AppDefaults.openRouterProvider,
        message: 'Invalid API key. Check settings.',
      );

      await service.setOpenRouterApiKey('new-openrouter-key');

      expect(
        await service.getProviderAuthFailure(AppDefaults.openRouterProvider),
        isNull,
      );
    });

    test('custom provider auth failure is provider scoped', () async {
      final secureValues = <String, String>{};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            switch (call.method) {
              case MethodChannelMethods.storeCustomProviderApiKey:
                final args = Map<String, Object?>.from(call.arguments! as Map);
                secureValues[args['provider']! as String] =
                    args['apiKey']! as String;
                return null;
            }
            throw MissingPluginException();
          });
      final service = SettingsService();

      await service.recordProviderAuthFailure(
        provider: 'tokenguard',
        message: 'Invalid API key. Check settings.',
      );

      expect(
        (await service.getProviderAuthFailure('tokenguard'))?.message,
        'Invalid API key. Check settings.',
      );

      await service.setCustomProviderApiKey('tokenguard', 'new-key');

      expect(await service.getProviderAuthFailure('tokenguard'), isNull);
      expect(secureValues['tokenguard'], 'new-key');
    });

    test('keeps the width of the text field within its limits', () async {
      SharedPreferences.setMockInitialValues({});
      final service = SettingsService();
      expect(await service.getSourceFieldShare(), AppDefaults.sourceFieldShare);

      await service.setSourceFieldShare(0.5);
      expect(await service.getSourceFieldShare(), 0.5);

      await service.setSourceFieldShare(0.99);
      expect(
        await service.getSourceFieldShare(),
        AppDefaults.sourceFieldShareMax,
      );

      await service.setSourceFieldShare(double.nan);
      expect(await service.getSourceFieldShare(), AppDefaults.sourceFieldShare);
    });
  });
}
