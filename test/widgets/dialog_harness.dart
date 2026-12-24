import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_single_press.dart';

import '../app_window.dart';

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
  final palette = isDark ? AppPalette.dark : AppPalette.light;
  await pumpAppWindow(
    tester,
    Material(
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
    size: window,
    locale: locale,
    menuFontSize: menuFontSize,
    isDark: isDark,
    reducesMotion: reducesMotion,
    inApp: (pages) => AppSinglePress(child: pages),
  );
}

/// The colours of all veils that are drawn. The page has none.
List<Color> veilsOf(WidgetTester tester) => [
  for (final barrier in tester.widgetList<ModalBarrier>(
    find.byType(ModalBarrier),
  ))
    ?barrier.color,
];
