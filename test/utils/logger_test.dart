import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel(MethodChannelMethods.channelName);
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final logger = getLogger('ShortcutService');
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    final previousLevel = Logger.root.level;
    final subscription = setupLogging();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() async {
      await subscription.cancel();
      Logger.root.level = previousLevel;
      debugDefaultTargetPlatformOverride = null;
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  test('forwards a record to native on macOS', () async {
    logger.warning('Failed to set model');
    await Future<void>.delayed(Duration.zero);

    expect(calls.single.method, 'appendLog');
    expect(calls.single.arguments, {
      'logger': 'ShortcutService',
      'message': '[WARNING] Failed to set model',
    });
  });

  test('forwards records in the order they were logged', () async {
    logger
      ..info('Started')
      ..warning('Failed to set model')
      ..info('Finished');
    await Future<void>.delayed(Duration.zero);

    expect(calls.map((call) => call.method), everyElement('appendLog'));
    expect(calls.map((call) => call.arguments), [
      {'logger': 'ShortcutService', 'message': '[INFO] Started'},
      {'logger': 'ShortcutService', 'message': '[WARNING] Failed to set model'},
      {'logger': 'ShortcutService', 'message': '[INFO] Finished'},
    ]);
  });

  test('does not forward on another platform', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    logger.warning('Failed to set model');
    await Future<void>.delayed(Duration.zero);

    expect(calls, isEmpty);
  });

  test('never forwards the error object or the stack trace', () async {
    logger.warning(
      'Failed to set model',
      Exception('private error marker'),
      StackTrace.fromString('private stack trace marker'),
    );
    await Future<void>.delayed(Duration.zero);

    expect(calls.single.arguments, {
      'logger': 'ShortcutService',
      'message': '[WARNING] Failed to set model',
    });
  });

  test('a failed forward is not logged again', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      // Fail once so a feedback loop can be detected without hanging.
      if (calls.length == 1) {
        throw PlatformException(code: 'APPEND_FAILED');
      }
      return null;
    });

    logger.warning('Failed to set model');
    await Future<void>.delayed(Duration.zero);

    expect(calls.single.method, 'appendLog');
  });
}
