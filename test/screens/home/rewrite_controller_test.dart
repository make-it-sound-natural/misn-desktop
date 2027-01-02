import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';
import 'package:make_it_sound_natural/screens/home/home_news.dart';
import 'package:make_it_sound_natural/screens/home/home_settings.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_controller.dart';
import 'package:make_it_sound_natural/screens/home_flow_state.dart';
import 'package:make_it_sound_natural/services/hosted_account.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(MethodChannelMethods.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  String marked(String word) =>
      '---BALANCED---\n$word balanced\n---CASUAL---\n$word casual\n'
      '---FORMAL---\n$word formal\n---CONCISE---\n$word concise';

  late TextEditingController source;
  late HomeSettings settings;
  late RewriteController controller;
  late List<HomeNews> news;
  late List<String> calls;
  late Future<String> Function(String text) generate;
  late Future<bool> Function() replace;

  /// Sends what the native side reports.
  Future<void> report(String method, [Object? arguments]) async {
    await messenger.handlePlatformMessage(
      MethodChannelMethods.channelName,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall(method, arguments),
      ),
      (_) {},
    );
    await pumpEventQueue();
  }

  test('ignores delayed shortcut events after next run', () async {
    final service = ShortcutService();
    final account = HostedAccount();
    service.account = account;
    addTearDown(() {
      service.account = null;
      account.dispose();
    });
    account.applySnapshot({'revision': 1, 'generation': 1, 'mode': 'byok'});
    Map<String, Object> event(String id, String text) => {
      'runId': id,
      'mode': 'byok',
      'generation': 1,
      'provider': 'openrouter',
      'value': text,
    };
    await report('onTextCaptured', event('A', 'first'));
    await report('onTextCaptured', event('B', 'second'));
    await report('onVariantsGenerated', event('A', marked('old')));
    await report('onRewriteFailed', {
      ...event('A', ''),
      'reason': 'auth',
      'message': 'old',
    });
    await report('onRewriteStopped', event('A', ''));
    expect(source.text, 'second');
    expect(controller.state.isProcessing, isTrue);
    await report('onVariantsGenerated', event('B', marked('new')));
    expect(controller.state.variants.first.text, 'new balanced');
    account.applySnapshot({
      'revision': 2,
      'generation': 2,
      'mode': 'misn',
      'status': 'signedIn',
    });
    await report('onTextCaptured', event('A', 'late'));
    expect(source.text, 'second');
  });

  /// Puts MISN to work until the test is over.
  HostedAccount useHosted({
    String status = 'signedIn',
    int? remaining,
    int generation = 1,
  }) {
    final service = ShortcutService();
    final account = HostedAccount()
      ..applySnapshot({
        'revision': 1,
        'generation': generation,
        'mode': 'misn',
        'status': status,
        if (remaining != null) 'quota': {'limit': 10, 'remaining': remaining},
      });
    service.account = account;
    addTearDown(() {
      service.account = null;
      account.dispose();
    });
    return account;
  }

  /// Presses the shortcut of the MISN route over [text].
  Future<void> captureHosted(String id, String text, {int generation = 1}) =>
      report(MethodChannelMethods.onTextCaptured, {
        'runId': id,
        'mode': 'misn',
        'generation': generation,
        'provider': 'misn',
        'value': text,
      });

  test('native decides about every hosted rewrite', () async {
    source.text = 'earlier';
    await controller.toggle();
    final results = controller.state.variants;
    expect(results, hasLength(4));

    for (final (status, remaining, reason) in [
      ('guest', 0, RewriteFailureReason.misnQuota),
      ('signedIn', 0, RewriteFailureReason.misnQuota),
      ('signedOut', null, RewriteFailureReason.misnSignIn),
      ('unknown', null, RewriteFailureReason.misnKeychain),
    ]) {
      useHosted(status: status, remaining: remaining);
      calls.clear();
      news.clear();
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        details: {'reason': reason.name, 'message': ''},
      );
      source.text = 'next';

      await controller.toggle();

      expect(calls.where((name) => name == 'generateVariants'), hasLength(1));
      expect(news.whereType<RunFailed>().single.failure.reason, reason);
      expect(controller.state.variants, results);
      expect(source.text, 'next');
    }
  });

  test('a shortcut keeps the draft it replaces', () async {
    final account = useHosted();
    expect(controller.hasDraft, isFalse);

    await captureHosted('A', 'first');
    await captureHosted('B', 'second');
    expect(controller.hasDraft, isFalse);

    account.applySnapshot({
      'revision': 2,
      'generation': 2,
      'mode': 'misn',
      'status': 'signedIn',
    });
    await captureHosted('C', 'third', generation: 2);
    expect(controller.hasDraft, isFalse);

    source.text = 'my draft';
    await captureHosted('D', 'fourth', generation: 2);
    expect(source.text, 'fourth');
    expect(controller.hasDraft, isTrue);

    account.applySnapshot({
      'revision': 3,
      'generation': 3,
      'mode': 'misn',
      'status': 'signedOut',
    });
    expect(controller.hasDraft, isTrue);

    controller.restoreDraft();
    expect(source.text, 'my draft');
    expect(controller.hasDraft, isFalse);

    source.text = 'edited';
    controller.restoreDraft();
    expect(source.text, 'edited');

    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys()) {
      expect('${prefs.get(key)}', isNot(contains('my draft')));
      expect('${prefs.get(key)}', isNot(contains('fourth')));
    }
  });

  test('the draft changes places with an edited text', () async {
    useHosted();
    source.text = 'my draft';
    await captureHosted('A', 'selection');
    source.text = 'edited selection';

    controller.restoreDraft();
    expect(source.text, 'my draft');
    expect(controller.hasDraft, isTrue);

    controller.restoreDraft();
    expect(source.text, 'edited selection');

    source.text = ' ';
    controller.restoreDraft();
    expect(source.text, 'my draft');
    expect(controller.hasDraft, isFalse);
  });

  test('a direct provider keeps no draft', () async {
    source.text = 'my draft';
    await report(MethodChannelMethods.onTextCaptured, 'selection');
    expect(controller.hasDraft, isFalse);
  });

  Future<void> runShortcut({required String word}) async {
    await report(MethodChannelMethods.onTextCaptured, word);
    await report(MethodChannelMethods.onVariantsGenerated, marked(word));
  }

  // The service lives as long as the app, so a controller also shows what the
  // tests before it have reported.
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'api_provider': 'openrouter',
      'openai_model': 'acme/writer',
      'llm_custom_models': ['{"provider":"openrouter","slug":"acme/writer"}'],
      'default_variant': 'Formal',
    });
    calls = [];
    news = [];
    generate = (text) async => marked(text);
    replace = () async => true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return switch (call.method) {
        MethodChannelMethods.getStoredOpenRouterApiKey => 'key',
        MethodChannelMethods.generateVariants => await generate(
          switch (call.arguments) {
            // With an account the route goes with the text.
            final Map<Object?, Object?> request => request['text']! as String,
            final text => text! as String,
          },
        ),
        MethodChannelMethods.replaceTextInOriginalApp => await replace(),
        _ => null,
      };
    });
    source = TextEditingController();
    settings = HomeSettings(SettingsService());
    await settings.refresh();
    controller = RewriteController(
      settings: settings,
      source: source,
      onNews: news.add,
    )..start();
    await pumpEventQueue();
    news.clear();
  });

  tearDown(() {
    controller.dispose();
    settings.dispose();
    source.dispose();
    messenger.setMockMethodCallHandler(channel, null);
  });

  group('A run of the window', () {
    test('ends with four variants and the default one selected', () async {
      source.text = '  one ';
      final run = controller.toggle();
      expect(controller.state.isProcessing, isTrue);
      expect(controller.state.run?.text, 'one');
      expect(news.single, isA<RunStarted>());

      await run;
      expect(controller.state.isProcessing, isFalse);
      expect(controller.state.variants, hasLength(4));
      expect(controller.state.selectedIndex, 2);
      expect(controller.state.appliedIndex, isNull);
      expect(controller.state.sourceText, 'one');
    });

    test('does nothing without a text', () async {
      final before = controller.state;
      source.clear();
      await controller.toggle();

      expect(controller.state, same(before));
      expect(news, isEmpty);
    });

    test('asks for the settings while no provider is ready', () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('openai_model', '');
      await settings.refresh();
      source.text = 'one';
      await controller.toggle();

      expect(news.single, isA<SetupNeeded>());
      expect(controller.state.isProcessing, isFalse);
    });

    test('waits until the provider is known', () async {
      final check = settings.refresh();
      source.text = 'one';
      final run = controller.toggle();
      expect(controller.state.isProcessing, isFalse);

      await check;
      await run;
      expect(controller.state.sourceText, 'one');
      expect(news.single, isA<RunStarted>());
    });

    test('can be stopped, and its answer comes too late', () async {
      final before = controller.state.variants;
      final answer = Completer<String>();
      generate = (_) => answer.future;
      source.text = 'one';
      final run = controller.toggle();
      await pumpEventQueue();
      await controller.toggle();

      expect(controller.state.isProcessing, isFalse);
      expect(news.last, isA<RunCancelled>());
      expect(calls, contains('cancelRewrite'));

      answer.complete(marked('late'));
      await run;
      expect(controller.state.variants, same(before));
    });

    test('brings the old variants back when it fails', () async {
      source.text = 'one';
      await controller.toggle();
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        message: 'No more requests today',
      );
      source.text = 'two';
      await controller.toggle();

      expect(controller.state.phase, HomeFlowPhase.variants);
      expect(controller.state.sourceText, 'one');
      expect(
        (news.last as RunFailed).failure.message,
        contains('No more requests today'),
      );
    });

    test('tells the reason of a failure once', () async {
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        message: 'The connection is off',
        details: const {
          'reason': 'offline',
          'message': 'The connection is off',
          'provider': 'openrouter',
        },
      );
      source.text = 'one';
      await controller.toggle();
      await pumpEventQueue();

      final failure = news.whereType<RunFailed>().single.failure;
      expect(failure.reason, RewriteFailureReason.offline);
      expect(failure.providerName, 'OpenRouter');
    });

    test('opens the settings when the native side misses something', () async {
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        details: const {'reason': 'setup', 'message': 'No model'},
      );
      source.text = 'one';
      await controller.toggle();

      expect(news.last, isA<SetupNeeded>());
      expect(controller.state.isProcessing, isFalse);
    });

    test('says that the language is missing', () async {
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        details: const {'reason': 'language', 'message': 'No language'},
      );
      source.text = 'one';
      await controller.toggle();

      final failure = news.whereType<RunFailed>().single.failure;
      expect(failure.reason, RewriteFailureReason.language);
      expect(news.whereType<SetupNeeded>(), isEmpty);
    });

    test('ends without a word when it was stopped elsewhere', () async {
      generate = (_) => throw PlatformException(code: 'CANCELLED');
      source.text = 'one';
      await controller.toggle();
      await pumpEventQueue();

      expect(news.single, isA<RunStarted>());
      expect(controller.state.isProcessing, isFalse);
    });

    test('shows a rejected key in the place of the variants', () async {
      generate = (_) async {
        await SettingsService().recordProviderAuthFailure(
          provider: 'openrouter',
          message: 'No such key',
        );
        throw PlatformException(code: 'API_ERROR', message: 'No such key');
      };
      source.text = 'one';
      await controller.toggle();

      expect(controller.state.phase, HomeFlowPhase.error);
      expect(controller.state.errorProviderName, 'OpenRouter');
      expect(controller.state.errorMessage, 'No such key');
      expect(news.whereType<RunFailed>(), isEmpty);

      final answer = Completer<String>();
      generate = (_) => answer.future;
      final retry = controller.retry();
      await pumpEventQueue();
      expect(controller.state.isProcessing, isTrue);
      controller.cancel();
      expect(controller.state.phase, HomeFlowPhase.error);
      expect(controller.state.errorMessage, 'No such key');
      answer.complete(marked('late'));
      await retry;

      generate = (text) async => marked(text);
      source.text = 'something else';
      await controller.retry();
      expect(controller.state.sourceText, 'one');
      expect(source.text, 'one');
    });
  });

  group('After a refused key', () {
    setUp(() async {
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        details: const {
          'reason': 'auth',
          'message': 'No such key',
          'provider': 'openrouter',
        },
      );
      source.text = 'one';
      await controller.toggle();
      expect(controller.state.phase, HomeFlowPhase.error);
      news.clear();
    });

    test('another failure of the window takes its place', () async {
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        details: const {'reason': 'offline', 'message': 'No connection'},
      );
      source.text = 'two';
      await controller.toggle();

      expect(
        (news.last as RunFailed).failure.reason,
        RewriteFailureReason.offline,
      );
      expect(controller.state.errorProviderName, isNull);
      expect(controller.state.phase, HomeFlowPhase.empty);
    });

    test('another failure of the shortcut takes its place', () async {
      await report(MethodChannelMethods.onTextCaptured, 'two');
      await report(MethodChannelMethods.onRewriteStopped);
      expect(controller.state.errorProviderName, isNull);

      await report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'limit',
        'message': 'Too many requests',
      });
      expect(controller.state.errorProviderName, isNull);
    });

    test('it comes back when the shortcut is stopped in the window', () async {
      await report(MethodChannelMethods.onTextCaptured, 'two');
      controller.cancel();

      expect(controller.state.errorProviderName, 'OpenRouter');
    });

    for (final isShortcut in [false, true]) {
      test('Retry takes the text of a cancelled run of the '
          '${isShortcut ? 'shortcut' : 'window'}', () async {
        final asked = <String>[];
        final answer = Completer<String>();
        generate = (_) => answer.future;
        if (isShortcut) {
          await report(MethodChannelMethods.onTextCaptured, 'two');
        } else {
          source.text = 'two';
          unawaited(controller.toggle());
          await pumpEventQueue();
        }
        controller.cancel();

        generate = (text) async {
          asked.add(text);
          return marked(text);
        };
        await controller.retry();

        expect(asked, ['two']);
        expect(source.text, 'two');
        answer.complete(marked('late'));
      });
    }
  });

  group('A run of the shortcut', () {
    test('shows in the window and marks what was pasted', () async {
      await report(MethodChannelMethods.onTextCaptured, 'chat');
      expect(source.text, 'chat');
      expect(controller.state.run?.starter, RewriteStarter.shortcut);

      await report(MethodChannelMethods.onVariantsGenerated, marked('chat'));
      expect(controller.state.isProcessing, isFalse);
      expect(controller.state.selectedIndex, 2);
      expect(controller.state.appliedIndex, isNull);

      await report(MethodChannelMethods.onSuccess);
      expect(controller.state.appliedIndex, 2);
      expect(controller.state.sourceText, 'chat');
    });

    test('marks the paste also when all reports come at once', () async {
      unawaited(report(MethodChannelMethods.onTextCaptured, 'chat'));
      unawaited(
        report(MethodChannelMethods.onVariantsGenerated, marked('chat')),
      );
      await report(MethodChannelMethods.onSuccess);

      expect(controller.state.appliedIndex, 2);
    });

    test('takes the place of a run of the window', () async {
      final answer = Completer<String>();
      generate = (_) => answer.future;
      source.text = 'one';
      final run = controller.toggle();
      await runShortcut(word: 'chat');
      answer.complete(marked('one'));
      await run;

      expect(controller.state.variants.first.text, 'chat balanced');
    });

    test('says that nothing was pasted into another window', () async {
      await runShortcut(word: 'chat');
      await report(MethodChannelMethods.onStatusChanged, 'window_changed');

      expect(controller.state.selectedIndex, isNull);
      expect(controller.state.appliedIndex, isNull);
      expect(news.last, isA<ResultNotPasted>());
    });

    test('says so also when all reports come at once', () async {
      unawaited(report(MethodChannelMethods.onTextCaptured, 'chat'));
      unawaited(
        report(MethodChannelMethods.onVariantsGenerated, marked('chat')),
      );
      await report(MethodChannelMethods.onStatusChanged, 'window_changed');

      expect(controller.state.variants.first.text, 'chat balanced');
      expect(controller.state.selectedIndex, isNull);
      expect(controller.state.appliedIndex, isNull);
      expect(news.last, isA<ResultNotPasted>());
    });

    test('is there for a window that opens later', () async {
      await runShortcut(word: 'chat');
      final field = TextEditingController();
      addTearDown(field.dispose);
      final later = RewriteController(
        settings: settings,
        source: field,
        onNews: (_) {},
      )..start();
      addTearDown(later.dispose);
      await pumpEventQueue();

      expect(field.text, 'chat');
      expect(later.state.variants.first.text, 'chat balanced');
    });

    test('ends in the window before the reason of a failure comes', () async {
      await runShortcut(word: 'old');
      await report(MethodChannelMethods.onTextCaptured, 'chat');
      await report(MethodChannelMethods.onRewriteStopped);
      expect(controller.state.isProcessing, isFalse);
      expect(controller.state.sourceText, 'old');
      expect(news.last, isA<RunStarted>());

      await report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'offline',
        'message': 'The connection is off',
      });
      final failure = (news.last as RunFailed).failure;
      expect(failure.reason, RewriteFailureReason.offline);
      expect(controller.state.variants.first.text, 'old balanced');
    });

    test('goes on when another shortcut fails', () async {
      await report(MethodChannelMethods.onTextCaptured, 'chat');
      await report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'selection',
        'message': 'Nothing is selected',
      });

      expect(controller.state.isProcessing, isTrue);
      expect(news.last, isA<RunFailed>());

      await report(MethodChannelMethods.onRewriteStopped);
      expect(controller.state.isProcessing, isFalse);
    });

    test('says that the model did not see a screenshot', () async {
      await runShortcut(word: 'chat');
      await report(MethodChannelMethods.onScreenshotSkipped, 'permission');

      expect(
        (news.last as ScreenshotSkipped).reason,
        ScreenshotSkipReason.permission,
      );
      expect(controller.state.variants.first.text, 'chat balanced');
    });

    test('can be stopped in the window', () async {
      await report(MethodChannelMethods.onTextCaptured, 'chat');
      controller.cancel();

      expect(controller.state.isProcessing, isFalse);
      expect(news.last, isA<RunCancelled>());
      expect(calls, contains('cancelRewrite'));
    });
  });

  group('A provider that is changed during a run', () {
    setUp(() async {
      await SettingsService().setProvider('openai');
      await SettingsService().recordProviderAuthFailure(
        provider: 'openai',
        message: 'Wrong key',
      );
      await SettingsService().setProvider('openrouter');
      await settings.refresh();
      source.text = 'one';
    });

    Future<String?> failureOf(String provider) async =>
        (await SettingsService().getProviderAuthFailure(provider))?.message;

    test('does not get the good answer of the other one', () async {
      generate = (text) async {
        await SettingsService().setProvider('openai');
        return marked(text);
      };
      await controller.toggle();

      expect(controller.state.hasVariants, isTrue);
      expect(await failureOf('openai'), 'Wrong key');
    });

    test('does not get the good answer to a shortcut either', () async {
      await report(MethodChannelMethods.onTextCaptured, 'one');
      await SettingsService().setProvider('openai');
      await report(MethodChannelMethods.onVariantsGenerated, marked('one'));
      await report(MethodChannelMethods.onSuccess);

      expect(await failureOf('openai'), 'Wrong key');
    });

    test('tells of a refused key only in the place of the variants', () async {
      generate = (_) => throw PlatformException(
        code: 'API_ERROR',
        details: const {
          'reason': 'auth',
          'provider': 'openrouter',
          'message': 'User not found',
        },
      );
      source.text = 'one';
      await controller.toggle();
      await pumpEventQueue();

      expect(controller.state.phase, HomeFlowPhase.error);
      expect(news.whereType<RunFailed>(), isEmpty);

      // What goes wrong later is told again.
      await report(MethodChannelMethods.onRewriteFailed, {
        'reason': 'other',
        'message': 'Not that one',
      });
      expect(news.whereType<RunFailed>(), hasLength(1));
    });

    test('leaves the refused key to the one that was asked', () async {
      generate = (_) async {
        await SettingsService().setProvider('openai');
        throw PlatformException(
          code: 'API_ERROR',
          details: {
            'reason': 'auth',
            'provider': 'openrouter',
            'message': 'User not found',
          },
        );
      };
      await controller.toggle();

      expect(controller.state.phase, HomeFlowPhase.error);
      expect(controller.state.errorProviderName, 'OpenRouter');
      expect(controller.state.errorMessage, 'User not found');
      expect(news.whereType<RunFailed>(), isEmpty);
    });
  });

  group('Applying', () {
    setUp(() => runShortcut(word: 'chat'));

    test('moves the mark when the text was really replaced', () async {
      await report(MethodChannelMethods.onSuccess);
      final done = controller.apply(0);
      expect(controller.state.selectedIndex, 0);
      expect(controller.state.appliedIndex, 2, reason: 'not replaced yet');
      expect(controller.flashIndex, 0);

      await done;
      expect(controller.state.appliedIndex, 0);
      expect((news.last as VariantApplied).isReplaced, isTrue);
      expect((news.last as VariantApplied).variant.text, 'chat balanced');
    });

    test('claims only a copy when nothing was replaced', () async {
      await report(MethodChannelMethods.onSuccess);
      replace = () async => false;
      await controller.apply(0);

      expect(controller.state.selectedIndex, 0);
      expect(controller.state.appliedIndex, isNull);
      expect((news.last as VariantApplied).isReplaced, isFalse);
    });

    test(
      'only copies a variant of a text that is not in the other app',
      () async {
        await report(MethodChannelMethods.onSuccess);
        source.text = 'a letter';
        await controller.toggle();
        calls.clear();
        await controller.apply(0);

        expect(
          calls,
          isNot(contains(MethodChannelMethods.replaceTextInOriginalApp)),
        );
        expect(controller.state.selectedIndex, 0);
        expect(controller.state.appliedIndex, isNull);
        final told = news.last as VariantApplied;
        expect(told.variant.text, 'a letter balanced');
        expect(told.isReplaced, isFalse);
      },
    );

    test('replaces the text again that the window has rewritten', () async {
      await runShortcut(word: 'chat\n');
      await controller.toggle();
      expect(controller.state.sourceText, 'chat');
      await controller.apply(0);

      expect(controller.state.appliedIndex, 0);
      expect((news.last as VariantApplied).isReplaced, isTrue);
    });

    test('does not happen while a new run goes on', () async {
      await report(MethodChannelMethods.onTextCaptured, 'next');
      calls.clear();
      await controller.apply(0);

      expect(calls, isEmpty);
    });

    test('does not mark newer variants', () async {
      final replaced = Completer<bool>();
      replace = () => replaced.future;
      final done = controller.apply(0);
      await runShortcut(word: 'next');
      replaced.complete(true);
      await done;

      expect(controller.state.variants.first.text, 'next balanced');
      expect(controller.state.appliedIndex, isNull);
    });

    test('the last one counts when two overlap', () async {
      final first = Completer<bool>();
      replace = () => first.future;
      final slow = controller.apply(0);
      replace = () async => true;
      await controller.apply(1);
      first.complete(true);
      await slow;

      expect(controller.state.appliedIndex, 1);
      expect(controller.state.selectedIndex, 1);
      expect(news.whereType<VariantApplied>(), hasLength(1));
    });

    test('a style taken in the bubble meanwhile knows better', () async {
      final replaced = Completer<bool>();
      replace = () => replaced.future;
      final done = controller.apply(1);
      await report(MethodChannelMethods.onStyleTaken, {
        'variant': 'Formal',
        'replaced': true,
      });
      expect(controller.state.appliedIndex, 2);
      replaced.complete(false);
      await done;

      expect(controller.state.appliedIndex, 2);
    });

    test('a second click on the same card changes nothing', () async {
      final replaced = Completer<bool>();
      replace = () => replaced.future;
      calls.clear();
      final done = controller.apply(1);
      await controller.apply(1);
      replaced.complete(true);
      await done;

      expect(calls, [MethodChannelMethods.replaceTextInOriginalApp]);
      expect(controller.state.appliedIndex, 1);
      final told = news.whereType<VariantApplied>().single;
      expect(told.isReplaced, isTrue);
    });

    test('goes on with the card that was chosen last meanwhile', () async {
      final texts = <String>[];
      final replaced = Completer<bool>();
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != MethodChannelMethods.replaceTextInOriginalApp) {
          return null;
        }
        texts.add(call.arguments as String);
        return texts.length > 1 || await replaced.future;
      });
      final done = controller.apply(0);
      await controller.apply(1);
      await controller.apply(3);
      expect(texts, ['chat balanced']);
      replaced.complete(true);
      await done;

      expect(texts, ['chat balanced', 'chat concise']);
      expect(controller.state.appliedIndex, 3);
      final told = news.whereType<VariantApplied>().single;
      expect(told.variant.text, 'chat concise');
    });

    test('drops a card that waits when newer results come', () async {
      final replaced = Completer<bool>();
      replace = () => replaced.future;
      final done = controller.apply(0);
      await controller.apply(1);
      await runShortcut(word: 'next');
      calls.clear();
      replaced.complete(true);
      await done;

      expect(calls, isEmpty);
      expect(controller.state.appliedIndex, isNull);
      expect(news.whereType<VariantApplied>(), isEmpty);
    });

    test('copying changes nothing else', () async {
      final before = controller.state;
      controller.copy(1);

      expect(controller.state, same(before));
      expect(news.last, isA<VariantCopied>());
    });
  });

  test('applies the chosen style, or the default one when none is', () async {
    await report(MethodChannelMethods.onTextCaptured, 'one');
    await report(MethodChannelMethods.onVariantsGenerated, marked('one'));
    controller
      ..choose(1)
      ..applyChosen();
    await pumpEventQueue();
    expect(controller.state.appliedIndex, 1);

    await report(MethodChannelMethods.onStatusChanged, 'window_changed');
    expect(controller.state.selectedIndex, isNull);
    controller.applyChosen();
    await pumpEventQueue();
    expect(controller.state.appliedIndex, 2);
  });

  test('knows that the user writes on until new results come', () async {
    await runShortcut(word: 'one');
    expect(controller.isWritingOn, isFalse);

    controller.noteTyping();
    expect(controller.isWritingOn, isTrue);

    await runShortcut(word: 'two');
    expect(controller.isWritingOn, isFalse);
  });

  test('goes from style to style in a circle', () async {
    await runShortcut(word: 'chat');
    controller.chooseBeside(1);
    expect(controller.state.selectedIndex, 3);
    controller.chooseBeside(1);
    expect(controller.state.selectedIndex, 0);
    controller.chooseBeside(-1);
    expect(controller.state.selectedIndex, 3);
    expect(controller.defaultIndex, 2);
  });

  test('tells about the context and about texts that cannot change', () async {
    await report(MethodChannelMethods.storeContext, {
      'text': 'more',
      'replace': false,
    });
    expect((news.last as ContextTaken).isAppended, isTrue);

    await report(MethodChannelMethods.onNotEditable, 'reason');
    expect(news.last, isA<TextNotEditable>());

    await report(MethodChannelMethods.openSettings);
    expect(news.last, isA<SettingsRequested>());
  });
}
