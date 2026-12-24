import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_access_controller.dart';

import 'onboarding_test_support.dart';

void main() {
  late FakeSetup setup;
  late OnboardingAccessController controller;
  late int changes;

  setUp(() {
    setup = FakeSetup();
    controller = OnboardingAccessController(
      check: setup.checkAccess,
      request: setup.requestAccess,
    );
    changes = 0;
    controller.addListener(() => changes++);
  });

  test('says nothing new when it finds no permission by itself', () async {
    await controller.look();

    expect(controller.access, OnboardingAccess.missing);
    expect(changes, 0);
  });

  test('finds the permission by itself', () async {
    setup.hasAccess = true;

    await controller.look();

    expect(controller.access, OnboardingAccess.granted);
    expect(changes, 1);
  });

  test('counts every look of the user that finds nothing', () async {
    await controller.checkAgain();
    await controller.checkAgain();

    expect(controller.access, OnboardingAccess.stillMissing);
    expect(controller.misses, 2);
    expect(changes, 2);
  });

  test('a request that is not granted at once is no failed look', () async {
    await controller.request();

    expect(controller.access, OnboardingAccess.stillMissing);
    expect(controller.misses, 0);
  });

  test('asks macOS only once at a time', () async {
    final pause = setup.pause = Completer<void>();
    final first = controller.request();
    final second = controller.request();
    pause.complete();
    await Future.wait([first, second]);

    expect(setup.calls, ['request access']);

    await controller.request();

    expect(setup.calls, ['request access', 'request access']);
  });

  test('looks for what the user has done in System Settings', () async {
    await controller.welcomeBack();

    expect(controller.access, OnboardingAccess.missing);
    expect(controller.misses, 0, reason: 'nobody has tried anything yet');

    await controller.request();
    await controller.welcomeBack();

    expect(controller.misses, 1);

    setup.hasAccess = true;
    await controller.welcomeBack();

    expect(controller.access, OnboardingAccess.granted);
  });

  test('what cannot be found out counts as missing', () async {
    setup.error = PlatformException(code: 'broken');

    await controller.look();
    expect(controller.access, OnboardingAccess.missing);

    await controller.request();
    expect(controller.access, OnboardingAccess.stillMissing);

    await controller.checkAgain();
    expect(controller.misses, 1);

    setup
      ..error = null
      ..hasAccess = true;
    await controller.request();
    expect(controller.access, OnboardingAccess.granted);
  });

  test('a late answer does not take the permission away', () async {
    final pause = setup.pause = Completer<void>();
    final late = controller.checkAgain();
    setup
      ..pause = null
      ..hasAccess = true;
    await controller.look();
    setup.hasAccess = false;
    pause.complete();
    await late;

    expect(controller.access, OnboardingAccess.granted);
    expect(changes, 1);
  });

  test('an answer after the end is dropped', () async {
    final pause = setup.pause = Completer<void>();
    final late = [
      controller.look(),
      controller.checkAgain(),
      controller.request(),
    ];
    controller.dispose();
    setup.hasAccess = true;
    pause.complete();
    await Future.wait(late);

    expect(changes, 0);
  });
}
