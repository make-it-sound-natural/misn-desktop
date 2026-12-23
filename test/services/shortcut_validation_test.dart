import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';

import 'native_side_stub.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NativeSideStub native;

  setUp(() => native = NativeSideStub());

  Future<({bool isValid, String? takenBy})> answerTo(Object? answer) {
    native.answers[MethodChannelMethods.validateShortcut] = () => answer;
    return ShortcutService().validateShortcut('cmd+shift+k');
  }

  test('a free shortcut is valid', () async {
    expect(
      await answerTo({'isValid': true, 'conflictName': null}),
      (isValid: true, takenBy: null),
    );
    expect(native.argumentsOf(MethodChannelMethods.validateShortcut), [
      'cmd+shift+k',
    ]);
  });

  test('a taken shortcut names what uses it', () async {
    expect(
      await answerTo({'isValid': false, 'conflictName': 'Spotlight'}),
      (isValid: false, takenBy: 'Spotlight'),
    );
  });

  test('any other failure has no name', () async {
    const refused = (isValid: false, takenBy: null);

    expect(
      await answerTo({'isValid': false, 'conflictName': 'Invalid format'}),
      refused,
    );
    expect(
      await answerTo({'isValid': false, 'conflictName': null}),
      refused,
    );
    expect(await answerTo(null), refused);
    expect(await answerTo('nonsense'), refused);
  });

  test('an error of native is no name either', () async {
    native.answers[MethodChannelMethods.validateShortcut] = () =>
        throw PlatformException(code: 'INVALID_ARGUMENT', message: 'Not text');

    expect(
      await ShortcutService().validateShortcut('cmd+shift+k'),
      (isValid: false, takenBy: null),
    );
  });

  test('without native a shortcut cannot be checked', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel(MethodChannelMethods.channelName),
          null,
        );

    expect(
      await ShortcutService().validateShortcut('cmd+shift+k'),
      (isValid: false, takenBy: null),
    );
  });
}
