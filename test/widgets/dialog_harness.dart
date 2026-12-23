import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';

/// Shows a page of the settings in the colour [hue] with an "open" button.
Future<void> pumpDialogPage(
  WidgetTester tester, {
  required void Function(BuildContext context) onOpen,
  AppHue Function(AppPalette palette)? hue,
  bool isDark = false,
  Size window = const Size(1180, 720),
  double menuFontSize = 14,
  Locale locale = const Locale('en'),
  bool reducesMotion = false,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = window;
  addTearDown(tester.view.reset);
  final palette = isDark ? AppPalette.dark : AppPalette.light;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(menuFontSize: menuFontSize),
      darkTheme: AppTheme.dark(menuFontSize: menuFontSize),
      themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, app) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reducesMotion),
        child: AppSinglePress(child: app!),
      ),
      home: Material(
        child: AppHueScope(
          hue: hue?.call(palette) ?? palette.neutral,
          ground: AppGround.section,
          child: Center(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () => onOpen(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The colours of all veils that are drawn. The page has none.
List<Color> veilsOf(WidgetTester tester) => [
  for (final barrier in tester.widgetList<ModalBarrier>(
    find.byType(ModalBarrier),
  ))
    ?barrier.color,
];
