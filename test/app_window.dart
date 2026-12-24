import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';

/// Shows [home] in a window of the app that is as large as [size].
///
/// [inApp] puts something between the app and its pages, [aroundApp] around
/// the whole app.
Future<void> pumpAppWindow(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(1180, 720),
  Locale? locale = const Locale('en'),
  double menuFontSize = AppDefaults.menuFontSize,
  bool isDark = false,
  bool reducesMotion = false,
  Widget Function(Widget pages)? inApp,
  Widget Function(Widget app)? aroundApp,
}) {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  final app = MaterialApp(
    theme: AppTheme.light(menuFontSize: menuFontSize),
    darkTheme: AppTheme.dark(menuFontSize: menuFontSize),
    themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, pages) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reducesMotion),
      child: inApp?.call(pages!) ?? pages!,
    ),
    home: home,
  );
  return tester.pumpWidget(aroundApp?.call(app) ?? app);
}
