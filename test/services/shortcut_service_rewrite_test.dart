import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';
import 'package:make_it_sound_natural/models/style_taken.dart';
import 'package:make_it_sound_natural/services/settings_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'native_side_stub.dart';

void main() {
  late NativeSideStub native;
  late ShortcutService service;

  /// Collects what a stream says during a test.
  List<T> listenTo<T>(Stream<T> stream) {
    final events = <T>[];
    final subscription = stream.listen(events.add);
    addTearDown(subscription.cancel);
    return events;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    native = NativeSideStub();
    service = ShortcutService();
  });

  group('a failed shortcut', () {
    test('brings the window to the front and says why', () async {
      final failures = listenTo(service.failureStream);

      await native.send(MethodChannelMethods.onRewriteFailed, {
        'reason': 'offline',
        'message': 'The network is down',
        'provider': AppDefaults.openAiProvider,
      });
      await pumpEventQueue();

      expect(
        native.calls.map((call) => call.method),
        contains(MethodChannelMethods.bringToForeground),
      );
      final failure = failures.single;
      expect(failure.reason, RewriteFailureReason.offline);
      expect(failure.message, 'The network is down');
      expect(failure.providerName, 'OpenAI');
    });

    test('knows a network failure by the name that native sends', () async {
      final failures = listenTo(service.failureStream);

      await native.send(MethodChannelMethods.onRewriteFailed, {
        'reason': 'network',
        'message': 'A TLS error occurred',
      });
      await pumpEventQueue();

      expect(failures.single.reason, RewriteFailureReason.network);
    });

    test('has marked the provider when the rejected key is told', () async {
      final settings = SettingsService();
      String? savedMessage;
      final subscription = service.failureStream.listen((failure) async {
        savedMessage = (await settings.getProviderAuthFailure(
          AppDefaults.openAiProvider,
        ))?.message;
      });
      addTearDown(subscription.cancel);

      await native.send(MethodChannelMethods.onRewriteFailed, {
        'reason': 'auth',
        'message': 'Wrong key',
        'provider': AppDefaults.openAiProvider,
      });
      await pumpEventQueue();

      expect(savedMessage, 'Wrong key');
    });

    test('has a reason of its own in every case', () async {
      final failures = listenTo(service.failureStream);

      for (final reason in RewriteFailureReason.values) {
        await native.send(MethodChannelMethods.onRewriteFailed, {
          'reason': reason.name,
          'message': '',
        });
      }
      await native.send(MethodChannelMethods.onRewriteFailed, {
        'reason': 'something newer',
        'message': 'Text',
      });
      await pumpEventQueue();

      expect(failures.map((failure) => failure.reason), [
        ...RewriteFailureReason.values,
        RewriteFailureReason.other,
      ]);
    });
  });

  test('an answer proves the key of the provider that was asked', () async {
    final settings = SettingsService();
    for (final provider in ['openai', 'openrouter']) {
      await settings.recordProviderAuthFailure(
        provider: provider,
        message: 'Wrong key',
      );
    }
    await settings.setProvider('openrouter');
    await native.send(MethodChannelMethods.onTextCaptured, 'one');
    await settings.setProvider('openai');
    // It cannot be pasted when the user has gone to another window.
    await native.send(MethodChannelMethods.onVariantsGenerated, 'One');
    await pumpEventQueue();

    expect(await settings.getProviderAuthFailure('openrouter'), isNull);
    expect(await settings.getProviderAuthFailure('openai'), isNotNull);
  });

  test('a run that is over without a text is told to the window', () async {
    var count = 0;
    final subscription = service.rewriteCancelledStream.listen((_) => count++);
    addTearDown(subscription.cancel);

    await native.send(MethodChannelMethods.onRewriteStopped);
    await pumpEventQueue();

    expect(count, 1);
    expect(native.calls, isEmpty);
  });

  test('a style that was taken in the bubble', () async {
    final taken = listenTo<StyleTaken>(service.styleTakenStream);

    await native.send(MethodChannelMethods.onStyleTaken, {
      'variant': 'Formal',
      'replaced': true,
    });
    await native.send(MethodChannelMethods.onStyleTaken, {
      'variant': 'Concise',
      'replaced': false,
    });
    await native.send(MethodChannelMethods.onStyleTaken, {'variant': 'New'});
    await pumpEventQueue();

    expect(taken.map((style) => (style.kind, style.isReplaced)), [
      (CorrectionVariantKind.formal, true),
      (CorrectionVariantKind.concise, false),
    ]);
  });

  test('a skipped screenshot leaves the window where it is', () async {
    final skipped = listenTo(service.screenshotSkippedStream);

    for (final reason in ScreenshotSkipReason.values) {
      await native.send(MethodChannelMethods.onScreenshotSkipped, reason.name);
    }
    await pumpEventQueue();

    expect(skipped, ScreenshotSkipReason.values);
    expect(native.calls, isEmpty);
  });

  group('a rewrite of the window', () {
    test('that was stopped ends quietly', () async {
      final records = <LogRecord>[];
      final log = Logger.root.onRecord.listen(records.add);
      addTearDown(log.cancel);
      final failures = listenTo(service.failureStream);
      native.answers[MethodChannelMethods.generateVariants] = () =>
          throw PlatformException(code: MethodChannelMethods.cancelledCode);

      await expectLater(
        service.generateVariants('Text'),
        throwsA(
          isA<PlatformException>().having(
            (error) => error.code,
            'code',
            MethodChannelMethods.cancelledCode,
          ),
        ),
      );
      await pumpEventQueue();

      expect(failures, isEmpty);
      expect(records, isEmpty);
    });

    test('that has failed carries the reason and marks the key', () async {
      final failures = listenTo(service.failureStream);
      native.answers[MethodChannelMethods.generateVariants] = () =>
          throw PlatformException(
            code: 'API_ERROR',
            message: 'Wrong key',
            details: const {
              'reason': 'auth',
              'message': 'Wrong key',
              'provider': AppDefaults.anthropicProvider,
            },
          );

      Object? details;
      try {
        await service.generateVariants('Text');
      } on PlatformException catch (error) {
        details = error.details;
      }

      expect(details, isA<RewriteFailure>());
      final failure = details! as RewriteFailure;
      expect(failure.reason, RewriteFailureReason.auth);
      expect(failure.providerName, 'Anthropic');
      final saved = await SettingsService().getProviderAuthFailure(
        AppDefaults.anthropicProvider,
      );
      expect(saved?.message, 'Wrong key');
      // Whoever has called hears of it, nobody else.
      expect(failures, isEmpty);
    });

    test('is stopped by one call', () async {
      await service.cancelRewrite();

      expect(native.calls.single.method, MethodChannelMethods.cancelRewrite);
    });
  });

  test('knows whether there is anything to delete', () async {
    native.answers[MethodChannelMethods.hasDiagnostics] = () => false;
    expect(await service.hasDiagnostics(), isFalse);

    native.answers[MethodChannelMethods.hasDiagnostics] = () => true;
    expect(await service.hasDiagnostics(), isTrue);

    native.answers[MethodChannelMethods.hasDiagnostics] = () =>
        throw PlatformException(code: 'NO_ANSWER');
    expect(await service.hasDiagnostics(), isTrue);
  });

  test('gives native the look and the words of the app', () async {
    await service.setAppearance(themeMode: ThemeMode.dark, textScale: 1.25);
    await service.setBubbleTexts({'done': 'Fertig'});

    expect(native.argumentsOf(MethodChannelMethods.setAppearance), [
      {'theme': 'dark', 'textScale': 1.25},
    ]);
    expect(native.argumentsOf(MethodChannelMethods.setBubbleTexts), [
      {'done': 'Fertig'},
    ]);
  });
}
