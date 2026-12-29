import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/constants/shortcut_status.dart';
import 'package:make_it_sound_natural/main.dart' as app;
import 'package:make_it_sound_natural/models/accessibility_context_mode.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';
import 'package:make_it_sound_natural/models/reasoning_effort.dart';
import 'package:make_it_sound_natural/models/request_speed.dart';
import 'package:make_it_sound_natural/models/screen_recording_permission_status.dart';
import 'package:make_it_sound_natural/models/screenshot_context_mode.dart';
import 'package:make_it_sound_natural/models/target_profile.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/services/target_profile_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('starts offline without a provider', () async {
    const channel = MethodChannel(MethodChannelMethods.channelName);
    final calls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Future<Object?> record(MethodCall call) async {
      calls.add(call.method);
      return null;
    }

    messenger.setMockMethodCallHandler(channel, record);
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    for (final mode in [ProcessingMode.undecided, ProcessingMode.misn]) {
      await ShortcutService().syncSettings(mode);
      expect(calls, isNot(contains('getApiKey')));
      expect(calls, isNot(contains('setProvider')));
      expect(calls, isNot(contains('refreshAccount')));
    }
  });

  group('route isolation', () {
    final service = ShortcutService();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel(MethodChannelMethods.channelName);
    final settings = SettingsService();
    setUp(() async {
      SharedPreferences.setMockInitialValues({'api_provider': 'openrouter'});
      service.account = HostedAccount()
        ..applySnapshot({
          'mode': 'misn',
          'status': 'signedIn',
          'revision': 1,
          'generation': 2,
        });
      await settings.recordProviderAuthFailure(
        provider: 'openrouter',
        message: 'original',
      );
    });
    tearDown(() {
      service.account?.dispose();
      service.account = null;
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('startup confirms route before applying all saved keys', () async {
      SharedPreferences.setMockInitialValues({
        'app_shortcut': 'Cmd+Shift+J',
        'app_shortcut_replace': 'Cmd+Shift+K',
        'app_shortcut_append': 'Cmd+Shift+L',
      });
      final calls = <String>[];
      final registrations = <String, Object?>{};
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        if (call.method == 'registerShortcut') registrations.clear();
        if (call.method.endsWith('Shortcut') &&
            call.method.startsWith('update')) {
          registrations[call.method] = call.arguments;
        }
        if (call.method == 'getAccount' || call.method == 'configureMode') {
          return {
            'stored': true,
            'mode': 'misn',
            'revision': 2,
            'generation': 2,
          };
        }
        return null;
      });
      final previous = service.account;
      final account = await app.startShortcuts(() async {});
      addTearDown(() {
        service.account = previous;
        account.dispose();
      });
      for (final method in [
        'registerShortcut',
        'enableShortcuts',
        'updateShortcut',
      ]) {
        expect(
          calls.indexOf(method),
          greaterThan(calls.indexOf('configureMode')),
        );
      }
      expect(calls, contains('configureMode'));
      expect(registrations, {
        'updateShortcut': 'Cmd+Shift+J',
        'updateReplaceShortcut': 'Cmd+Shift+K',
        'updateAppendShortcut': 'Cmd+Shift+L',
      });
    });

    test('reports early shortcut errors only for the newest run', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      final reasons = <String>[];
      final subscription = service.failureStream.listen(
        (failure) => reasons.add(failure.reason.name),
      );
      addTearDown(subscription.cancel);
      Future<void> send(String method, String id, [String? reason]) async {
        await messenger.handlePlatformMessage(
          MethodChannelMethods.channelName,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, {
              'mode': 'misn',
              'generation': 2,
              'runId': id,
              'reason': ?reason,
            }),
          ),
          (_) {},
        );
        await Future<void>.delayed(Duration.zero);
      }

      for (final reason in ['access', 'selection', 'setup']) {
        await send('onShortcutStarted', reason);
        await send('onRewriteFailed', 'old', 'auth');
        await send('onRewriteFailed', reason, reason);
      }
      expect(reasons, ['access', 'selection', 'setup']);
      expect(
        (await settings.getProviderAuthFailure('openrouter'))?.message,
        'original',
      );
    });

    test('keeps provider failure after hosted success', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.arguments, {
          'text': 'source',
          'mode': 'misn',
          'generation': 2,
        });
        return 'answer';
      });
      await service.generateVariants('source');
      expect(
        (await settings.getProviderAuthFailure('openrouter'))?.message,
        'original',
      );
    });

    test('never falls back', () async {
      var requests = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        requests++;
        throw PlatformException(
          code: 'API_ERROR',
          details: {'reason': 'misnUnavailable'},
        );
      });
      await expectLater(
        service.generateVariants('source'),
        throwsA(isA<PlatformException>()),
      );
      expect(requests, 1);
      expect(
        (await settings.getProviderAuthFailure('openrouter'))?.message,
        'original',
      );
    });

    test('uses actual provider despite settings change', () async {
      service.account!.applySnapshot({
        'mode': 'byok',
        'revision': 2,
        'generation': 3,
      });
      final route = {
        'runId': 'X',
        'mode': 'byok',
        'provider': 'openrouter',
        'generation': 3,
      };
      Future<void> deliver(String event) async {
        await messenger.handlePlatformMessage(
          MethodChannelMethods.channelName,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(event, {...route, 'value': 'sample'}),
          ),
          (_) {},
        );
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }

      await settings.setProvider('anthropic');
      await deliver('onTextCaptured');
      await deliver('onVariantsGenerated');
      expect(await settings.getProviderAuthFailure('openrouter'), isNull);
    });
  });

  group('ShortcutService logging', () {
    const channel = MethodChannel(MethodChannelMethods.channelName);
    late List<LogRecord> records;

    setUp(() {
      final root = Logger.root;
      final previousLevel = root.level;
      root.level = Level.ALL;
      records = [];
      final subscription = root.onRecord.listen(records.add);
      addTearDown(subscription.cancel);
      addTearDown(() => root.level = previousLevel);
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
    });

    test(
      'a failed rewrite logs the error code, not the provider message',
      () async {
        const marker = 'private provider error marker';
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == MethodChannelMethods.generateVariants) {
                throw PlatformException(code: 'API_ERROR', message: marker);
              }
              return null;
            });

        final service = ShortcutService();
        await expectLater(
          service.generateVariants('Text to rewrite'),
          throwsA(
            isA<PlatformException>()
                .having((error) => error.code, 'code', 'API_ERROR')
                .having((error) => error.message, 'message', marker),
          ),
        );

        final messages = records.map((record) => record.message);
        expect(messages, anyElement(contains('API_ERROR')));
        expect(messages, everyElement(isNot(contains(marker))));
      },
    );

    test('what native cannot do is logged without its words', () async {
      SharedPreferences.setMockInitialValues({});
      const marker = 'private words of native';
      final service = ShortcutService();
      final calls = <Future<Object?> Function()>[
        service.initialize,
        service.checkAccessibilityPermissions,
        service.requestAccessibilityPermission,
        () => service.replaceTextInOriginalApp('Text'),
        () => service.setProvider('openai'),
        () => service.setCustomProviderConfig(
          provider: 'acme',
          baseUrl: 'https://acme.example/v1',
        ),
        () => service.setContext('Context'),
        () => service.setModel(provider: 'openai', model: 'gpt'),
        () => service.setCustomPrompt('Prompt'),
        () => service.setTargetProfile(null, selectionRequired: false),
        service.getDefaultPrompt,
        service.getDiagnosticsEnabled,
        () => service.setDiagnosticsEnabled(enabled: true),
        service.showDiagnosticsFolder,
        service.deleteDiagnostics,
        service.disableShortcuts,
        service.enableShortcuts,
        service.bringToForeground,
        () => service.checkScreenRecordingPermission(
          ScreenshotContextMode.fullScreen,
        ),
        () => service.requestScreenRecordingPermission(
          ScreenshotContextMode.fullScreen,
        ),
      ];

      // These let a missing native side through.
      final shortcuts = <Future<Object?> Function()>[
        () => service.updateShortcut('cmd+k'),
        () => service.updateReplaceShortcut('cmd+k'),
        () => service.updateAppendShortcut('cmd+k'),
      ];

      for (final (error, calls) in [
        (
          PlatformException(code: 'BROKEN', message: marker),
          [...calls, ...shortcuts],
        ),
        (MissingPluginException(marker), calls),
      ]) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (_) async => throw error);
        for (final call in calls) {
          records.clear();
          await call();

          final warnings = records.where(
            (record) => record.level == Level.WARNING,
          );
          expect(warnings, isNotEmpty);
          for (final warning in warnings) {
            expect(warning.message, isNot(contains(marker)));
            expect(warning.error, isA<Exception>());
          }
        }
      }
    });

    test('setting a target profile logs its id, not its name', () async {
      const profile = TargetProfile(
        id: 'custom-profile-id',
        name: 'private profile name marker',
        instruction: 'private instruction marker',
        source: TargetProfileSource.custom,
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);

      await ShortcutService().setTargetProfile(
        profile,
        selectionRequired: false,
      );

      final messages = records.map((record) => record.message);
      expect(messages, anyElement(contains(profile.id)));
      expect(messages, everyElement(isNot(contains(profile.name))));
      expect(messages, everyElement(isNot(contains(profile.instruction))));
    });
  });

  group('ShortcutService Accessibility permissions', () {
    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            null,
          );
    });

    test('checkAccessibilityPermissions uses no-prompt check method', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              calls.add(call);
              return call.method ==
                  MethodChannelMethods.checkAccessibilityPermissions;
            },
          );

      final granted = await ShortcutService().checkAccessibilityPermissions();

      expect(granted, isTrue);
      expect(
        calls.single.method,
        MethodChannelMethods.checkAccessibilityPermissions,
      );
    });

    test('requestAccessibilityPermission uses prompt request method', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              calls.add(call);
              return call.method ==
                  MethodChannelMethods.requestAccessibilityPermission;
            },
          );

      final granted = await ShortcutService().requestAccessibilityPermission();

      expect(granted, isTrue);
      expect(
        calls.single.method,
        MethodChannelMethods.requestAccessibilityPermission,
      );
    });
  });

  group('ShortcutService Context Storage', () {
    late ShortcutService service;
    late List<MethodCall> methodCalls;

    setUp(() async {
      // Reset shared preferences before each test
      SharedPreferences.setMockInitialValues({});

      // Initialize service
      service = ShortcutService();
      methodCalls = [];

      // Mock the method channel
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (methodCall) async {
              methodCalls.add(methodCall);
              return null;
            },
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            null,
          );
    });

    test('_handleStoreContext replaces context when replace is true', () async {
      // Setup: Store initial context
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('user_context', 'Old context text');

      // Listen to status stream
      final statusEvents = <ShortcutStatus>[];
      service.statusStream.listen(statusEvents.add);

      // Simulate storeContext call from native with replace=true
      const newText = 'Brand new context';
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            MethodChannelMethods.channelName,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(MethodChannelMethods.storeContext, {
                'text': newText,
                'replace': true,
              }),
            ),
            (_) {},
          );

      // Wait for async operations
      await Future<void>.delayed(const Duration(milliseconds: 100));

      // Verify context was replaced
      final storedContext = prefs.getString('user_context');
      expect(storedContext, equals(newText));

      // Verify status was emitted
      expect(statusEvents, contains(ShortcutStatus.contextReplaced));

      // Verify setContext was called on native side
      final setContextCalls = methodCalls
          .where((call) => call.method == MethodChannelMethods.setContext)
          .toList();
      expect(setContextCalls.length, equals(1));
      expect(setContextCalls.first.arguments, equals(newText));
    });

    test('_handleStoreContext appends context when replace is false', () async {
      // Setup: Store initial context
      final prefs = await SharedPreferences.getInstance();
      const oldContext = 'Existing context';
      await prefs.setString('user_context', oldContext);

      // Listen to status stream
      final statusEvents = <ShortcutStatus>[];
      service.statusStream.listen(statusEvents.add);

      // Simulate storeContext call from native with replace=false
      const additionalText = 'Additional context';
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            MethodChannelMethods.channelName,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(MethodChannelMethods.storeContext, {
                'text': additionalText,
                'replace': false,
              }),
            ),
            (_) {},
          );

      // Wait for async operations
      await Future<void>.delayed(const Duration(milliseconds: 100));

      // Verify context was appended with separator
      final storedContext = prefs.getString('user_context');
      expect(storedContext, equals('$oldContext\n\n---\n\n$additionalText'));

      // Verify status was emitted
      expect(statusEvents, contains(ShortcutStatus.contextAppended));

      // Verify setContext was called on native side with concatenated context
      final setContextCalls = methodCalls
          .where((call) => call.method == MethodChannelMethods.setContext)
          .toList();
      expect(setContextCalls.length, equals(1));
      expect(
        setContextCalls.first.arguments,
        equals('$oldContext\n\n---\n\n$additionalText'),
      );
    });

    test(
      '_handleStoreContext appends to empty context without separator',
      () async {
        // Setup: No initial context
        final prefs = await SharedPreferences.getInstance();

        // Listen to status stream
        final statusEvents = <ShortcutStatus>[];
        service.statusStream.listen(statusEvents.add);

        // Simulate storeContext call from native with replace=false
        const newText = 'First context entry';
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              MethodChannelMethods.channelName,
              const StandardMethodCodec().encodeMethodCall(
                const MethodCall(MethodChannelMethods.storeContext, {
                  'text': newText,
                  'replace': false,
                }),
              ),
              (_) {},
            );

        // Wait for async operations
        await Future<void>.delayed(const Duration(milliseconds: 100));

        // Verify context is just the new text
        // (no separator when appending to empty)
        final storedContext = prefs.getString('user_context');
        expect(storedContext, equals(newText));

        // Verify status was emitted
        expect(statusEvents, contains(ShortcutStatus.contextAppended));
      },
    );

    test('storeContext emits status even when window not visible', () async {
      // This test verifies that the status is always emitted,
      // regardless of window visibility (HomeScreen handles visibility logic)
      final statusEvents = <ShortcutStatus>[];
      service.statusStream.listen(statusEvents.add);

      // Simulate storeContext call
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            MethodChannelMethods.channelName,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(MethodChannelMethods.storeContext, {
                'text': 'Test context',
                'replace': true,
              }),
            ),
            (_) {},
          );

      // Wait for async operations
      await Future<void>.delayed(const Duration(milliseconds: 100));

      // Verify status was emitted
      expect(statusEvents, isNotEmpty);
      expect(statusEvents, contains(ShortcutStatus.contextReplaced));
    });
  });

  group('ShortcutService provider failures', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async => null,
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            null,
          );
    });

    test('onRewriteFailed emits what the provider says', () async {
      final service = ShortcutService();
      final errors = <String>[];
      final subscription = service.failureStream.listen(
        (failure) => errors.add(failure.message),
      );
      addTearDown(subscription.cancel);

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            MethodChannelMethods.channelName,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(MethodChannelMethods.onRewriteFailed, {
                'reason': 'limit',
                'message': 'Insufficient credits or quota.',
              }),
            ),
            (_) {},
          );

      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(errors, equals(['Insufficient credits or quota.']));
    });

    test(
      'a refused key is recorded in the settings and keeps its message',
      () async {
        final service = ShortcutService();
        final errors = <String>[];
        final subscription = service.failureStream.listen(
          (failure) => errors.add(failure.message),
        );
        addTearDown(subscription.cancel);

        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              MethodChannelMethods.channelName,
              const StandardMethodCodec().encodeMethodCall(
                const MethodCall(MethodChannelMethods.onRewriteFailed, {
                  'reason': 'auth',
                  'provider': 'openrouter',
                  'message': 'Invalid API key. Check settings.',
                }),
              ),
              (_) {},
            );

        await Future<void>.delayed(const Duration(milliseconds: 100));

        final failure = await SettingsService().getProviderAuthFailure(
          'openrouter',
        );
        expect(failure?.message, 'Invalid API key. Check settings.');
        expect(errors, contains('Invalid API key. Check settings.'));
      },
    );

    test('variants clear active provider auth failure', () async {
      ShortcutService();
      SharedPreferences.setMockInitialValues({'api_provider': 'openrouter'});
      final settings = SettingsService();
      await settings.recordProviderAuthFailure(
        provider: 'openrouter',
        message: 'Invalid API key. Check settings.',
      );

      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            MethodChannelMethods.channelName,
            const StandardMethodCodec().encodeMethodCall(
              const MethodCall(
                MethodChannelMethods.onVariantsGenerated,
                '---BALANCED---\nDone.',
              ),
            ),
            (_) {},
          );

      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(await settings.getProviderAuthFailure('openrouter'), isNull);
    });
  });

  group('ShortcutService target profile sync', () {
    late List<MethodCall> methodCalls;

    setUp(() {
      methodCalls = [];
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              return null;
            },
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            null,
          );
    });

    Object? argumentOf(String method) =>
        methodCalls.singleWhere((call) => call.method == method).arguments;

    test(
      'loadAndSyncSettings restores reasoning and defaults stale values',
      () async {
        final prefs = await SharedPreferences.getInstance();
        for (final value in [
          'none',
          'low',
          'medium',
          'high',
          'retired-level',
        ]) {
          await prefs.setString('reasoning_effort', value);
          methodCalls.clear();
          await ShortcutService().loadAndSyncSettings();
          expect(
            argumentOf(MethodChannelMethods.setReasoningEffort),
            value == 'retired-level' ? 'low' : value,
          );
        }
      },
    );

    test('loadAndSyncSettings sends what the user has set up', () async {
      SharedPreferences.setMockInitialValues({
        'user_context': 'For a client',
        'custom_prompt': 'Be brief',
        'default_variant': 'Formal',
      });
      await ShortcutService().loadAndSyncSettings();

      expect(argumentOf(MethodChannelMethods.setContext), 'For a client');
      expect(argumentOf(MethodChannelMethods.setCustomPrompt), 'Be brief');
      expect(argumentOf(MethodChannelMethods.setDefaultVariant), 'Formal');
      expect(
        methodCalls.map((call) => call.method),
        containsAll([
          MethodChannelMethods.updateShortcut,
          MethodChannelMethods.updateReplaceShortcut,
          MethodChannelMethods.updateAppendShortcut,
        ]),
      );
    });

    test('syncs no destination when the saved model is unavailable', () async {
      for (final saved in [
        <String, String>{},
        {
          'api_provider': 'openrouter',
          'openai_model': 'removed/model',
        },
      ]) {
        SharedPreferences.setMockInitialValues(saved);
        methodCalls.clear();
        await ShortcutService().loadAndSyncSettings();
        expect(argumentOf(MethodChannelMethods.setProvider), isEmpty);
        expect(argumentOf(MethodChannelMethods.setModel), isEmpty);
      }
    });

    test('loadAndSyncSettings sends the effective speed once', () async {
      for (final savedSpeed in ['ultrafast', 'retired-tier']) {
        SharedPreferences.setMockInitialValues({
          'api_provider': AppDefaults.openAiProvider,
          'openai_model': 'gpt-6-luna',
          'request_speed': savedSpeed,
        });
        methodCalls.clear();

        await ShortcutService().loadAndSyncSettings();

        expect(
          argumentOf(MethodChannelMethods.setRequestSpeed),
          savedSpeed == 'ultrafast' ? 'ultrafast' : 'standard',
        );
      }
    });

    test(
      'setModel sends the saved OpenAI preferences unchanged',
      () async {
        SharedPreferences.setMockInitialValues({
          'request_speed': 'ultrafast',
          'reasoning_effort': 'none',
        });

        await ShortcutService().setModel(
          provider: AppDefaults.openAiProvider,
          model: 'gpt-6-luna',
        );

        expect(methodCalls.map((call) => call.method), [
          MethodChannelMethods.setModel,
          MethodChannelMethods.setReasoningEffort,
          MethodChannelMethods.setRequestSpeed,
        ]);
        expect(argumentOf(MethodChannelMethods.setModel), 'gpt-6-luna');
        expect(argumentOf(MethodChannelMethods.setReasoningEffort), 'none');
        expect(argumentOf(MethodChannelMethods.setRequestSpeed), 'ultrafast');
      },
    );

    test('setModel resolves against the requested provider', () async {
      SharedPreferences.setMockInitialValues({
        'api_provider': AppDefaults.openRouterProvider,
        'openai_model': 'google/gemini-3-flash-preview',
        'request_speed': 'ultrafast',
        'reasoning_effort': 'none',
      });

      await ShortcutService().setModel(
        provider: AppDefaults.openAiProvider,
        model: 'gpt-6.1-sol',
      );

      expect(argumentOf(MethodChannelMethods.setReasoningEffort), 'none');
      expect(argumentOf(MethodChannelMethods.setRequestSpeed), 'ultrafast');
    });

    test('setRequestSpeed sends the effective level only', () async {
      await ShortcutService().setRequestSpeed(
        RequestSpeed.ultrafast,
        provider: AppDefaults.anthropicProvider,
      );

      expect(methodCalls, hasLength(1));
      expect(argumentOf(MethodChannelMethods.setRequestSpeed), 'fast');
      expect(await SettingsService().getRequestSpeed(), RequestSpeed.standard);
    });

    test('setRequestSpeed rethrows a native failure', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async => throw PlatformException(
              code: 'SAVE_FAILED',
              message: 'Native speed update failed',
            ),
          );

      await expectLater(
        ShortcutService().setRequestSpeed(
          RequestSpeed.fast,
          provider: AppDefaults.anthropicProvider,
        ),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            'SAVE_FAILED',
          ),
        ),
      );
    });

    test('setReasoningEffort sends the effective level only', () async {
      await ShortcutService().setReasoningEffort(
        ReasoningEffort.none,
        provider: AppDefaults.anthropicProvider,
      );

      expect(methodCalls, hasLength(1));
      expect(argumentOf(MethodChannelMethods.setReasoningEffort), 'low');
    });

    test('loadAndSyncSettings sends selected target profile', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('target_profile_selected_id', 'britishEnglish');
      await prefs.setBool('target_profile_selection_confirmed', true);

      await ShortcutService().loadAndSyncSettings();

      final calls = methodCalls
          .where((call) => call.method == MethodChannelMethods.setTargetProfile)
          .toList();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, containsPair('id', 'britishEnglish'));
      expect(calls.single.arguments, containsPair('selectionRequired', false));
    });

    test('loadAndSyncSettings sends screenshot context mode', () async {
      final settings = SettingsService();
      await settings.setScreenshotContextMode(ScreenshotContextMode.fullScreen);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              if (call.method ==
                  MethodChannelMethods.checkScreenRecordingPermission) {
                return {'status': 'granted'};
              }
              return null;
            },
          );

      await ShortcutService().loadAndSyncSettings();

      final calls = methodCalls
          .where(
            (call) =>
                call.method == MethodChannelMethods.setScreenshotContextMode,
          )
          .toList();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, 'fullScreen');
    });

    test(
      'loadAndSyncSettings promotes pending mode when permission granted',
      () async {
        SharedPreferences.setMockInitialValues({
          'screenshot_context_mode': 'off',
          'pending_screenshot_context_mode': 'fullScreen',
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods.checkScreenRecordingPermission) {
                  return {'status': 'granted'};
                }
                return null;
              },
            );

        await ShortcutService().loadAndSyncSettings();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('screenshot_context_mode'), 'fullScreen');
        expect(prefs.getString('pending_screenshot_context_mode'), isNull);
        expect(
          methodCalls.any(
            (call) =>
                call.method == MethodChannelMethods.setScreenshotContextMode &&
                call.arguments == 'fullScreen',
          ),
          isTrue,
        );
      },
    );

    test(
      'loadAndSyncSettings keeps pending mode inactive when permission missing',
      () async {
        SharedPreferences.setMockInitialValues({
          'screenshot_context_mode': 'off',
          'pending_screenshot_context_mode': 'activeApplication',
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods.checkScreenRecordingPermission) {
                  return {'status': 'manualGrantRequired'};
                }
                return null;
              },
            );

        await ShortcutService().loadAndSyncSettings();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('screenshot_context_mode'), 'off');
        expect(
          prefs.getString('pending_screenshot_context_mode'),
          'activeApplication',
        );
        expect(
          methodCalls.any(
            (call) =>
                call.method == MethodChannelMethods.setScreenshotContextMode &&
                call.arguments == 'off',
          ),
          isTrue,
        );
      },
    );

    test(
      'loadAndSyncSettings preserves active screenshot context when granted',
      () async {
        SharedPreferences.setMockInitialValues({
          'screenshot_context_mode': 'activeApplication',
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods.checkScreenRecordingPermission) {
                  return {'status': 'granted'};
                }
                return null;
              },
            );

        await ShortcutService().loadAndSyncSettings();

        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getString('screenshot_context_mode'), 'activeApplication');
        expect(prefs.getString('pending_screenshot_context_mode'), isNull);
      },
    );

    test('setScreenshotContextMode sends persisted value to native', () async {
      await ShortcutService().setScreenshotContextMode(
        ScreenshotContextMode.activeApplication,
      );

      final calls = methodCalls
          .where(
            (call) =>
                call.method == MethodChannelMethods.setScreenshotContextMode,
          )
          .toList();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, 'activeApplication');
    });

    test('loadAndSyncSettings sends accessibility context mode', () async {
      await SettingsService().setAccessibilityContextMode(
        AccessibilityContextMode.fieldAndNearby,
      );

      await ShortcutService().loadAndSyncSettings();

      final calls = methodCalls
          .where(
            (call) =>
                call.method == MethodChannelMethods.setAccessibilityContextMode,
          )
          .toList();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, 'fieldAndNearby');
    });

    test(
      'loadAndSyncSettings sends off when accessibility context was never set',
      () async {
        await ShortcutService().loadAndSyncSettings();

        final call = methodCalls.singleWhere(
          (call) =>
              call.method == MethodChannelMethods.setAccessibilityContextMode,
        );
        expect(call.arguments, 'off');
      },
    );

    test(
      'loadAndSyncSettings keeps accessibility context when screenshot '
      'permission is missing',
      () async {
        SharedPreferences.setMockInitialValues({
          'screenshot_context_mode': 'fullScreen',
          'accessibility_context_mode': 'field',
        });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods.checkScreenRecordingPermission) {
                  return {'status': 'manualGrantRequired'};
                }
                return null;
              },
            );

        await ShortcutService().loadAndSyncSettings();

        final screenshotCall = methodCalls.singleWhere(
          (call) =>
              call.method == MethodChannelMethods.setScreenshotContextMode,
        );
        final accessibilityCall = methodCalls.singleWhere(
          (call) =>
              call.method == MethodChannelMethods.setAccessibilityContextMode,
        );
        expect(screenshotCall.arguments, 'off');
        expect(accessibilityCall.arguments, 'field');
      },
    );

    test(
      'setAccessibilityContextMode sends persisted value to native',
      () async {
        await ShortcutService().setAccessibilityContextMode(
          AccessibilityContextMode.field,
        );

        final calls = methodCalls
            .where(
              (call) =>
                  call.method ==
                  MethodChannelMethods.setAccessibilityContextMode,
            )
            .toList();
        expect(calls, hasLength(1));
        expect(calls.single.arguments, 'field');
      },
    );

    test('requestScreenRecordingPermission sends mode to native', () async {
      final status = await ShortcutService().requestScreenRecordingPermission(
        ScreenshotContextMode.fullScreen,
      );

      final calls = methodCalls
          .where(
            (call) =>
                call.method ==
                MethodChannelMethods.requestScreenRecordingPermission,
          )
          .toList();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, 'fullScreen');
      expect(status, ScreenRecordingPermissionStatus.manualGrantRequired);
    });

    test('checkScreenRecordingPermission sends mode to native', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              if (call.method ==
                  MethodChannelMethods.checkScreenRecordingPermission) {
                return {'status': 'granted'};
              }
              return null;
            },
          );

      final status = await ShortcutService().checkScreenRecordingPermission(
        ScreenshotContextMode.fullScreen,
      );

      expect(status, ScreenRecordingPermissionStatus.granted);
      expect(
        methodCalls.single.method,
        MethodChannelMethods.checkScreenRecordingPermission,
      );
      expect(methodCalls.single.arguments, 'fullScreen');
    });

    test('checkScreenRecordingPermission skips native for off mode', () async {
      final status = await ShortcutService().checkScreenRecordingPermission(
        ScreenshotContextMode.off,
      );

      expect(status, ScreenRecordingPermissionStatus.granted);
      expect(methodCalls, isEmpty);
    });

    test(
      'requestScreenRecordingPermission skips native for off mode',
      () async {
        final status = await ShortcutService().requestScreenRecordingPermission(
          ScreenshotContextMode.off,
        );

        final calls = methodCalls
            .where(
              (call) =>
                  call.method ==
                  MethodChannelMethods.requestScreenRecordingPermission,
            )
            .toList();
        expect(status, ScreenRecordingPermissionStatus.granted);
        expect(calls, isEmpty);
      },
    );

    test('requestScreenRecordingPermission parses granted status', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              if (call.method ==
                  MethodChannelMethods.requestScreenRecordingPermission) {
                return {'status': 'granted'};
              }
              return null;
            },
          );

      final status = await ShortcutService().requestScreenRecordingPermission(
        ScreenshotContextMode.fullScreen,
      );

      expect(status, ScreenRecordingPermissionStatus.granted);
    });

    test('requestScreenRecordingPermission parses prompt status', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              if (call.method ==
                  MethodChannelMethods.requestScreenRecordingPermission) {
                return {'status': 'promptMayBeVisible'};
              }
              return null;
            },
          );

      final status = await ShortcutService().requestScreenRecordingPermission(
        ScreenshotContextMode.fullScreen,
      );

      expect(status, ScreenRecordingPermissionStatus.promptMayBeVisible);
    });

    test(
      'requestScreenRecordingPermission falls back for unknown status',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods.requestScreenRecordingPermission) {
                  return {'status': 'future'};
                }
                return null;
              },
            );

        final status = await ShortcutService().requestScreenRecordingPermission(
          ScreenshotContextMode.fullScreen,
        );

        expect(status, ScreenRecordingPermissionStatus.manualGrantRequired);
      },
    );

    test(
      'presentScreenRecordingPermissionGuide returns native result',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods
                        .presentScreenRecordingPermissionGuide) {
                  return true;
                }
                return null;
              },
            );

        final isGranted = await ShortcutService()
            .presentScreenRecordingPermissionGuide(
              title: 'Title',
              message: 'Message',
              dragInstruction: 'Drag',
              openSettings: 'Open',
              revealInFinder: 'Reveal',
              checkAgain: 'Check',
              cancel: 'Cancel',
              stillMissing: 'Missing',
              debugHint: 'Debug',
              openSettingsOnAppear: true,
            );

        final calls = methodCalls
            .where(
              (call) =>
                  call.method ==
                  MethodChannelMethods.presentScreenRecordingPermissionGuide,
            )
            .toList();
        expect(isGranted, isTrue);
        expect(calls, hasLength(1));
        expect(calls.single.arguments, containsPair('title', 'Title'));
        expect(
          calls.single.arguments,
          containsPair('openSettingsOnAppear', true),
        );
        expect(
          calls.single.arguments,
          containsPair('manualAddRequired', true),
        );
      },
    );

    test(
      'presentScreenRecordingPermissionGuide sends manual add flag',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              const MethodChannel(MethodChannelMethods.channelName),
              (call) async {
                methodCalls.add(call);
                if (call.method ==
                    MethodChannelMethods
                        .presentScreenRecordingPermissionGuide) {
                  return true;
                }
                return null;
              },
            );

        await ShortcutService().presentScreenRecordingPermissionGuide(
          title: 'Title',
          message: 'Message',
          dragInstruction: 'Drag',
          openSettings: 'Open',
          revealInFinder: 'Reveal',
          checkAgain: 'Check',
          cancel: 'Cancel',
          stillMissing: 'Missing',
          debugHint: 'Debug',
          manualAddRequired: false,
          openSettingsOnAppear: true,
        );

        final call = methodCalls.singleWhere(
          (call) =>
              call.method ==
              MethodChannelMethods.presentScreenRecordingPermissionGuide,
        );
        expect(call.arguments, containsPair('manualAddRequired', false));
      },
    );

    test('loadAndSyncSettings sends selected custom target profile', () async {
      final targetProfileService = TargetProfileService(
        idFactory: () => 'custom_gopnik',
      );
      final custom = await targetProfileService.createCustomProfile(
        name: 'гопник',
        instruction: 'разговаривай как гопник все на русском языке',
      );
      await targetProfileService.selectProfile(custom.id);

      await ShortcutService().loadAndSyncSettings();

      final calls = methodCalls
          .where((call) => call.method == MethodChannelMethods.setTargetProfile)
          .toList();
      final arguments = calls.single.arguments as Map<Object?, Object?>;
      expect(arguments['id'], 'custom_gopnik');
      expect(
        arguments['instruction'],
        'разговаривай как гопник все на русском языке',
      );
      expect(arguments['selectionRequired'], false);
    });

    test(
      'loadAndSyncSettings falls back when confirmed selection is missing',
      () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('target_profile_selection_confirmed', true);

        await ShortcutService().loadAndSyncSettings();

        final calls = methodCalls
            .where(
              (call) => call.method == MethodChannelMethods.setTargetProfile,
            )
            .toList();
        final arguments = calls.single.arguments as Map<Object?, Object?>;
        expect(arguments['id'], TargetProfileService.defaultProfileId);
        expect(arguments['selectionRequired'], false);
      },
    );

    test(
      'loadAndSyncSettings sends selectionRequired when unconfirmed',
      () async {
        await ShortcutService().loadAndSyncSettings();

        final calls = methodCalls
            .where(
              (call) => call.method == MethodChannelMethods.setTargetProfile,
            )
            .toList();
        expect(calls, hasLength(1));
        expect(calls.single.arguments, containsPair('selectionRequired', true));
      },
    );

    test(
      'loadAndSyncSettings does not sync removed custom instruction',
      () async {
        final targetProfileService = TargetProfileService(
          idFactory: () => 'custom_removed',
        );
        const removedInstruction = 'Rewrite in the retired team voice.';
        final custom = await targetProfileService.createCustomProfile(
          name: 'Retired team voice',
          instruction: removedInstruction,
        );
        await targetProfileService.selectProfile(custom.id);
        await targetProfileService.removeCustomProfile(custom.id);

        await ShortcutService().loadAndSyncSettings();

        final calls = methodCalls
            .where(
              (call) => call.method == MethodChannelMethods.setTargetProfile,
            )
            .toList();
        final arguments = calls.single.arguments as Map<Object?, Object?>;
        expect(arguments['id'], TargetProfileService.defaultProfileId);
        expect(arguments['instruction'], isNot(removedInstruction));
        expect(
          arguments['instruction'],
          'Rewrite in natural American English.',
        );
      },
    );
  });

  group('ShortcutService custom provider sync', () {
    late List<MethodCall> methodCalls;

    setUp(() {
      methodCalls = [];
      SharedPreferences.setMockInitialValues({
        'api_provider': 'tokenguard',
        'openai_model': 'kimi-k2.6',
        'llm_custom_providers': [
          jsonEncode({
            'id': 'tokenguard',
            'displayName': 'TokenGuard',
            'baseUrl': 'https://tokenguard.int.agrd.dev/api/v1',
            'isBuiltIn': false,
          }),
        ],
        'llm_custom_models': [
          jsonEncode({
            'provider': 'tokenguard',
            'slug': 'kimi-k2.6',
            'isBuiltIn': false,
            'isHidden': false,
          }),
        ],
        'target_profile_selection_confirmed': true,
        'target_profile_selected_id': 'americanEnglish',
      });
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              if (call.method ==
                  MethodChannelMethods.getStoredCustomProviderApiKey) {
                return '  custom-key  ';
              }
              return null;
            },
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            null,
          );
    });

    test('loadAndSyncSettings sends selected custom provider config', () async {
      await ShortcutService().loadAndSyncSettings();

      final calls = methodCalls.where((call) {
        return call.method == MethodChannelMethods.setCustomProviderConfig;
      }).toList();
      expect(calls, hasLength(1));
      expect(calls.single.arguments, {
        'provider': 'tokenguard',
        'baseUrl': 'https://tokenguard.int.agrd.dev/api/v1',
      });
      expect(
        methodCalls
            .where(
              (call) =>
                  call.method ==
                  MethodChannelMethods.getStoredCustomProviderApiKey,
            )
            .single
            .arguments,
        {'provider': 'tokenguard'},
      );
      expect(
        methodCalls.where((call) => '${call.arguments}'.contains('custom-key')),
        isEmpty,
      );
    });
  });

  group('ShortcutService Anthropic key sync', () {
    late List<MethodCall> methodCalls;

    setUp(() {
      methodCalls = [];
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            (call) async {
              methodCalls.add(call);
              if (call.method ==
                  MethodChannelMethods.getStoredAnthropicApiKey) {
                return 'ant-key';
              }
              return null;
            },
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(MethodChannelMethods.channelName),
            null,
          );
    });

    test('loadAndSyncSettings has native read the Anthropic key', () async {
      await ShortcutService().loadAndSyncSettings();

      final calls = methodCalls
          .where(
            (call) =>
                call.method == MethodChannelMethods.getStoredAnthropicApiKey,
          )
          .toList();
      expect(calls, hasLength(1));
      // Native has it then. It does not go back again.
      expect(methodCalls.where((call) => call.arguments == 'ant-key'), isEmpty);
    });
  });
}
