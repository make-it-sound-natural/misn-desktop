import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';

/// Stands in for the native side of the method channel: remembers what Dart
/// calls, answers it, and sends messages.
class NativeSideStub {
  /// Takes the place of native until the test is over.
  NativeSideStub() {
    _messenger.setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return answers[call.method]?.call();
    });
    addTearDown(() => _messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel(MethodChannelMethods.channelName);

  /// Everything that Dart has called.
  final List<MethodCall> calls = [];

  /// What the methods answer, or throw. The others answer null.
  final Map<String, Object? Function()> answers = {};

  /// The arguments of every call of [method].
  List<Object?> argumentsOf(String method) => [
    for (final call in calls)
      if (call.method == method) call.arguments,
  ];

  /// Sends a message to Dart, which has handled it when this is done.
  Future<void> send(String method, [Object? arguments]) =>
      _messenger.handlePlatformMessage(
        MethodChannelMethods.channelName,
        const StandardMethodCodec().encodeMethodCall(
          MethodCall(method, arguments),
        ),
        (_) {},
      );

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
}
