import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';

/// Shows [child] in a window of the app, as wide and as high as [window].
Future<void> pumpControl(
  WidgetTester tester,
  Widget child, {
  Size window = const Size(1180, 720),
  AlignmentGeometry alignment = Alignment.center,
  Locale locale = const Locale('en'),
  double menuFontSize = 14,
  bool reducesMotion = false,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = window;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(menuFontSize: menuFontSize),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducesMotion),
        child: AppFocusGroup(child: app!),
      ),
      home: Material(
        child: Align(alignment: alignment, child: child),
      ),
    ),
  );
}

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
