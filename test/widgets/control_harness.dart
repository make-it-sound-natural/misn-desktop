import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';

import '../app_window.dart';

/// Shows [child] in a window of the app, as wide and as high as [window].
Future<void> pumpControl(
  WidgetTester tester,
  Widget child, {
  Size window = const Size(1180, 720),
  AlignmentGeometry alignment = Alignment.center,
  Locale locale = const Locale('en'),
  double menuFontSize = 14,
  bool reducesMotion = false,
}) => pumpAppWindow(
  tester,
  Material(
    child: Align(alignment: alignment, child: child),
  ),
  size: window,
  locale: locale,
  menuFontSize: menuFontSize,
  reducesMotion: reducesMotion,
  inApp: (pages) => AppFocusGroup(child: pages),
);

/// A mouse that has not touched anything yet.
Future<TestGesture> addMouse(WidgetTester tester) async {
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: Offset.zero);
  addTearDown(mouse.removePointer);
  return mouse;
}

/// Clicks several [times] at [position], as people do who double-click
/// everything. There is a [gap] between the presses.
Future<void> clickQuickly(
  WidgetTester tester,
  Offset position, {
  int times = 2,
  Duration gap = const Duration(milliseconds: 180),
}) async {
  InputModality.ensureListening();
  Duration now() => Duration(
    microseconds: tester.binding.clock.now().microsecondsSinceEpoch,
  );
  final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await mouse.addPointer(location: position);
  for (var click = 0; click < times; click++) {
    await mouse.down(position, timeStamp: now());
    await mouse.up(timeStamp: now());
    // Several frames, so that a dialog can come in the meantime.
    for (var frame = 0; frame < 10; frame++) {
      await tester.pump(gap ~/ 10);
    }
  }
  await mouse.removePointer();
}
