import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/services/motion_preference.dart';

import 'native_side_stub.dart';

void main() {
  test('asks macOS at the start and follows every change', () async {
    final native = NativeSideStub();
    native.answers[MethodChannelMethods.getReduceMotion] = () => true;
    final motion = MotionPreference();
    addTearDown(motion.dispose);
    expect(motion.value, isFalse);

    await motion.load();
    expect(motion.value, isTrue);

    await native.send(MethodChannelMethods.onReduceMotionChanged, false);
    await pumpEventQueue();
    expect(motion.value, isFalse);
  });

  test('moves as usual when macOS gives no answer', () async {
    NativeSideStub();
    final motion = MotionPreference();
    addTearDown(motion.dispose);

    await motion.load();

    expect(motion.value, isFalse);
  });

  test('all native parts ask macOS in the same place', () {
    final askers = [
      for (final file in Directory('macos/Runner').listSync())
        if (file is File &&
            file.path.endsWith('.swift') &&
            file.readAsStringSync().contains(
              'accessibilityDisplayShouldReduceMotion',
            ))
          file.uri.pathSegments.last,
    ];

    expect(askers, ['ReduceMotionObserver.swift']);
  });
}
