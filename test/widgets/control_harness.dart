import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';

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
        child: app!,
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
