import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/processing_mode.dart';

/// The names of the keys of a US keyboard by their codes, as native tells them.
/// These are the ones that the tests press.
const Map<int, String> usKeyNames = {
  0x06: 'z',
  0x07: 'x',
  0x0c: 'q',
  0x0d: 'w',
  0x10: 'y',
  0x24: 'enter',
  0x25: 'l',
  0x26: 'j',
  0x28: 'k',
  0x2c: '/',
  0x30: 'tab',
  0x31: 'space',
  0x33: 'backspace',
  0x60: 'f5',
  0x6f: 'f12',
  0x7a: 'f1',
  0x7b: 'arrow left',
  0x7c: 'arrow right',
  0x7d: 'arrow down',
  0x7e: 'arrow up',
};

/// Sends a message from native to Dart, which has handled it when this is done.
Future<void> sendFromNative(String method, [Object? arguments]) =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          MethodChannelMethods.channelName,
          const StandardMethodCodec().encodeMethodCall(
            MethodCall(method, arguments),
          ),
          (_) {},
        );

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
  final Map<String, Object? Function()> answers = {
    MethodChannelMethods.getKeyNames: () => usKeyNames,
  };

  /// Keeps the route as native does: a [stored] one is known from the start,
  /// but it is not configured before Dart asks for that.
  void keepRoute(ProcessingMode? stored) {
    var revision = 0;
    Object? account({bool isConfigured = false}) => {
      'stored': isConfigured || stored != null,
      'mode': isConfigured && stored == null
          ? calls.last.arguments
          : (stored ?? ProcessingMode.undecided).name,
      'configured': isConfigured,
      'revision': isConfigured ? ++revision : revision,
      'generation': revision,
      'status': 'guest',
    };
    answers.addAll({
      MethodChannelMethods.getAccount: account,
      MethodChannelMethods.configureMode: () => account(isConfigured: true),
    });
  }

  /// The arguments of every call of [method].
  List<Object?> argumentsOf(String method) => [
    for (final call in calls)
      if (call.method == method) call.arguments,
  ];

  /// Sends a message to Dart, which has handled it when this is done.
  Future<void> send(String method, [Object? arguments]) =>
      sendFromNative(method, arguments);

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
}
