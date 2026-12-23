import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/services/window_service.dart';

void main() {
  const channel = MethodChannel(MethodChannelMethods.windowChannelName);

  /// Answers the calls of the test with [answer] and returns their names.
  List<String> listen(WidgetTester tester, {Object? Function()? answer}) {
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return answer?.call();
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    return calls;
  }

  testWidgets('sends one call for each wish', (tester) async {
    final calls = listen(tester);

    await WindowService.show();
    await WindowService.startDrag();
    await WindowService.clickTitleBar();

    // The names in WindowChannel.swift.
    expect(calls, ['showWindow', 'startWindowDrag', 'clickTitleBar']);
  });

  testWidgets('a call that fails does not reach the page', (tester) async {
    listen(tester, answer: () => throw PlatformException(code: 'gone'));

    await expectLater(WindowService.startDrag(), completes);
  });

  testWidgets('works without the native side', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMessageHandler(channel.name, (_) async => null);
    addTearDown(() => messenger.setMockMessageHandler(channel.name, null));

    await expectLater(WindowService.clickTitleBar(), completes);
  });
}
