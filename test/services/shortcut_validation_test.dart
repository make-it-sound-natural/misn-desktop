import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/models/shortcut_owner.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';

import 'native_side_stub.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NativeSideStub native;

  setUp(() => native = NativeSideStub());

  Future<({bool isValid, ShortcutOwner? takenBy})> answerTo(Object? answer) {
    native.answers[MethodChannelMethods.validateShortcut] = () => answer;
    return ShortcutService().validateShortcut('cmd+shift+k');
  }

  test('a free shortcut is valid', () async {
    expect(
      await answerTo({'isValid': true, 'takenBy': null}),
      (isValid: true, takenBy: null),
    );
    expect(native.argumentsOf(MethodChannelMethods.validateShortcut), [
      'cmd+shift+k',
    ]);
  });

  test('a taken shortcut names what uses it', () async {
    for (final owner in ShortcutOwner.values) {
      expect(
        await answerTo({'isValid': false, 'takenBy': owner.name}),
        (isValid: false, takenBy: owner),
      );
    }
  });

  test('any other failure has no name', () async {
    const refused = (isValid: false, takenBy: null);

    expect(
      await answerTo({'isValid': false, 'takenBy': 'somebody newer'}),
      refused,
    );
    expect(
      await answerTo({'isValid': false, 'takenBy': null}),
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

  test('native names the keys by their places', () async {
    native.answers[MethodChannelMethods.getKeyNames] = () => {
      0x00: 'q',
      0x7b: 'arrow left',
      // Nobody knows these.
      0x3e8: 'x',
      0x01: null,
    };
    expect(await ShortcutService().getKeyNames(), {
      PhysicalKeyboardKey.keyA: 'q',
      PhysicalKeyboardKey.arrowLeft: 'arrow left',
    });

    for (final answer in <Object? Function()>[
      () => null,
      () => throw PlatformException(code: 'BROKEN'),
    ]) {
      native.answers[MethodChannelMethods.getKeyNames] = answer;
      expect(await ShortcutService().getKeyNames(), isEmpty);
    }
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
