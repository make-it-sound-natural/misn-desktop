import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/main.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_side_stub.dart';

/// Registers the shortcuts as macOS does: it refuses keys that another
/// shortcut of the app still has.
class _HotKeys {
  _HotKeys(NativeSideStub native) {
    native.answers.addAll({
      MethodChannelMethods.registerShortcut: _registerAll,
      MethodChannelMethods.disableShortcuts: _working.clear,
      MethodChannelMethods.enableShortcuts: _registerAll,
      for (final shortcut in _keys.keys)
        shortcut: () {
          _keys[shortcut] = native.calls.last.arguments as String;
          _register(shortcut);
          return null;
        },
    });
  }

  /// The keys that the shortcuts should have, by the method that changes them.
  final Map<String, String> _keys = {
    MethodChannelMethods.updateShortcut: AppDefaults.correctionShortcut,
    MethodChannelMethods.updateReplaceShortcut: AppDefaults.replaceShortcut,
    MethodChannelMethods.updateAppendShortcut: AppDefaults.appendShortcut,
  };

  final Map<String, String> _working = {};

  /// The keys that work for Correction, Replace Context and Append Context.
  /// Null stands for a shortcut that is off.
  List<String?> get working => [
    for (final shortcut in _keys.keys) _working[shortcut],
  ];

  void _registerAll() => _keys.keys.forEach(_register);

  void _register(String shortcut) {
    _working.remove(shortcut);
    final keys = _keys[shortcut]!;
    if (!_working.containsValue(keys)) _working[shortcut] = keys;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const correction = AppDefaults.correctionShortcut;
  const replace = AppDefaults.replaceShortcut;
  const append = AppDefaults.appendShortcut;

  final service = ShortcutService();
  late NativeSideStub native;
  late _HotKeys hotKeys;

  setUp(() {
    native = NativeSideStub();
    hotKeys = _HotKeys(native);
  });
  tearDown(() {
    service.account?.dispose();
    service.account = null;
  });

  /// The shortcuts that work when the app has started with [saved] settings.
  Future<List<String?>> start(
    Map<String, Object> saved, {
    ProcessingMode? mode = ProcessingMode.byok,
  }) async {
    SharedPreferences.setMockInitialValues(saved);
    native.keepRoute(mode);
    await startShortcuts(() async {});
    return hotKeys.working;
  }

  for (final mode in [null, ProcessingMode.undecided, ProcessingMode.misn]) {
    test('asks no provider without an own key, $mode', () async {
      await start({}, mode: mode);

      expect(service.account!.configured, isTrue);
      final asked = native.calls.map((call) => call.method);
      for (final method in [
        MethodChannelMethods.getStoredApiKey,
        MethodChannelMethods.setProvider,
        MethodChannelMethods.refreshAccount,
      ]) {
        expect(asked, isNot(contains(method)));
      }
    });
  }

  test('an own key has its settings before the route is there', () async {
    await start({
      'api_provider': AppDefaults.openAiProvider,
      'openai_model': 'gpt-6-luna',
      'target_profile_selection_confirmed': true,
      'target_profile_selected_id': 'britishEnglish',
    });

    expect(service.account!.ready, isTrue);
    expect(native.argumentsOf(MethodChannelMethods.setProvider), [
      AppDefaults.openAiProvider,
    ]);
    expect(native.argumentsOf(MethodChannelMethods.setModel), ['gpt-6-luna']);
    expect(native.argumentsOf(MethodChannelMethods.setTargetProfile), [
      containsPair('id', 'britishEnglish'),
    ]);
    final asked = [for (final call in native.calls) call.method];
    for (final method in [
      MethodChannelMethods.setProvider,
      MethodChannelMethods.setModel,
      MethodChannelMethods.setTargetProfile,
    ]) {
      expect(
        asked.indexOf(method),
        lessThan(asked.indexOf(MethodChannelMethods.configureMode)),
        reason: method,
      );
    }
  });

  test('a shortcut can have the default keys of another one', () async {
    expect(
      await start({
        'app_shortcut': replace,
        'app_shortcut_replace': 'cmd+shift+x',
      }),
      [replace, 'cmd+shift+x', append],
    );
  });

  test('the shortcuts can have changed places', () async {
    expect(
      await start({
        'app_shortcut': replace,
        'app_shortcut_replace': append,
        'app_shortcut_append': correction,
      }),
      [replace, append, correction],
    );
  });

  test('an empty shortcut has its default keys', () async {
    expect(
      await start({
        'app_shortcut': '',
        'app_shortcut_replace': append,
        'app_shortcut_append': replace,
      }),
      [correction, append, replace],
    );
  });

  for (final error in [
    PlatformException(code: 'ERROR'),
    MissingPluginException(),
  ]) {
    test('a setting that native refuses holds up no other one, '
        '${error.runtimeType}', () async {
      for (final method in const [
        MethodChannelMethods.setReasoningEffort,
        MethodChannelMethods.setRequestSpeed,
        MethodChannelMethods.setDefaultVariant,
        MethodChannelMethods.setScreenshotContextMode,
        MethodChannelMethods.setAccessibilityContextMode,
      ]) {
        native.answers[method] = () => throw error;
      }

      await start({
        'screenshot_context_mode': 'fullScreen',
        'accessibility_context_mode': 'field',
        'custom_prompt': 'My prompt',
      });

      expect(native.argumentsOf(MethodChannelMethods.setCustomPrompt), [
        'My prompt',
      ]);
      expect(
        native.argumentsOf(MethodChannelMethods.setTargetProfile),
        hasLength(1),
      );
    });
  }

  for (final method in const [
    MethodChannelMethods.disableShortcuts,
    MethodChannelMethods.updateShortcut,
    MethodChannelMethods.updateReplaceShortcut,
    MethodChannelMethods.updateAppendShortcut,
    MethodChannelMethods.enableShortcuts,
  ]) {
    test('no shortcut is off when $method fails', () async {
      native.answers[method] = () => throw PlatformException(code: 'ERROR');

      expect(
        await start({
          'app_shortcut': 'cmd+shift+x',
          'app_shortcut_replace': 'cmd+shift+y',
          'app_shortcut_append': 'cmd+shift+z',
        }),
        everyElement(isNotNull),
      );
    });
  }

  test('an unexpected error leaves no shortcut off either', () async {
    SharedPreferences.setMockInitialValues({});
    await service.initialize();
    native.answers[MethodChannelMethods.updateShortcut] = () =>
        throw MissingPluginException();

    await expectLater(
      service.syncShortcuts(),
      throwsA(isA<MissingPluginException>()),
    );
    expect(hotKeys.working, [correction, replace, append]);
  });

  group('when the Keychain is locked', () {
    Object? locked() => throw PlatformException(code: 'KEYCHAIN_ERROR');

    test('native hears of everything but the keys', () async {
      native.answers.addAll({
        MethodChannelMethods.getStoredApiKey: locked,
        MethodChannelMethods.getStoredOpenRouterApiKey: locked,
        MethodChannelMethods.getStoredAnthropicApiKey: locked,
        MethodChannelMethods.getStoredCustomProviderApiKey: locked,
      });
      final errors = <Object?>[];
      final subscription = Logger.root.onRecord.listen(
        (record) => errors.add(record.error),
      );
      addTearDown(subscription.cancel);

      final keys = await start({
        'api_provider': 'acme',
        'openai_model': 'writer',
        'llm_custom_providers': [
          jsonEncode({
            'id': 'acme',
            'displayName': 'Acme',
            'baseUrl': 'https://acme.example/v1',
            'isBuiltIn': false,
          }),
        ],
        'llm_custom_models': [
          jsonEncode({'provider': 'acme', 'slug': 'writer'}),
        ],
        'app_shortcut': 'cmd+shift+x',
        'default_variant': 'Formal',
        'user_context': 'A letter',
        'accessibility_context_mode': 'field',
        'custom_prompt': 'Be brief',
        'target_profile_selection_confirmed': true,
        'target_profile_selected_id': 'britishEnglish',
      });

      expect(keys, ['cmd+shift+x', replace, append]);
      expect(native.argumentsOf(MethodChannelMethods.setProvider), ['acme']);
      expect(native.argumentsOf(MethodChannelMethods.setModel), ['writer']);
      expect(
        native.argumentsOf(MethodChannelMethods.setCustomProviderConfig),
        [
          {
            'provider': 'acme',
            'baseUrl': 'https://acme.example/v1',
          },
        ],
      );
      for (final (method, argument) in [
        (MethodChannelMethods.setContext, 'A letter'),
        (MethodChannelMethods.setDefaultVariant, 'Formal'),
        (MethodChannelMethods.setScreenshotContextMode, 'off'),
        (MethodChannelMethods.setAccessibilityContextMode, 'field'),
        (MethodChannelMethods.setCustomPrompt, 'Be brief'),
        (
          MethodChannelMethods.setTargetProfile,
          containsPair('id', 'britishEnglish'),
        ),
      ]) {
        expect(native.argumentsOf(method), [argument], reason: method);
      }
      expect(errors.nonNulls, hasLength(4));
      expect(errors.nonNulls, everyElement(isA<PlatformException>()));
    });

    test('the keys that can be read are still read', () async {
      native.answers[MethodChannelMethods.getStoredApiKey] = locked;

      await start({});

      // Native keeps what it reads.
      final asked = native.calls.map((call) => call.method);
      expect(
        asked,
        containsAll([
          MethodChannelMethods.getStoredApiKey,
          MethodChannelMethods.getStoredOpenRouterApiKey,
          MethodChannelMethods.getStoredAnthropicApiKey,
        ]),
      );
    });
  });
}
