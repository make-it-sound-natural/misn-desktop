import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_instant_look.dart';

void main() {
  Future<void> pumpBox(
    WidgetTester tester, {
    bool isDark = false,
    double menuFontSize = 14,
    double width = 100,
    bool reducesMotion = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: reducesMotion),
      child: MaterialApp(
        theme: AppTheme.light(menuFontSize: menuFontSize),
        darkTheme: AppTheme.dark(menuFontSize: menuFontSize),
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        themeAnimationStyle: AnimationStyle.noAnimation,
        home: AppInstantLook(
          child: Center(child: _Box(width: width)),
        ),
      ),
    ),
  );

  final box = find.byType(DecoratedBox).last;
  double width(WidgetTester tester) => tester.getSize(box).width;
  Color? color(WidgetTester tester) =>
      (tester.widget<DecoratedBox>(box).decoration as BoxDecoration).color;

  testWidgets('a new theme is there at once', (tester) async {
    await pumpBox(tester);
    expect(color(tester), AppPalette.light.page);

    await pumpBox(tester, isDark: true);
    expect(color(tester), AppPalette.dark.page);

    await tester.pump();
    expect(color(tester), AppPalette.dark.page);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a new text size is there at once', (tester) async {
    await pumpBox(tester);
    expect(width(tester), 100);

    await pumpBox(tester, menuFontSize: 21);
    expect(width(tester), 150);
  });

  testWidgets('everything else moves as before', (tester) async {
    await pumpBox(tester);
    await pumpBox(tester, isDark: true);
    await tester.pump();

    await pumpBox(tester, isDark: true, width: 200);
    expect(width(tester), 100);
    await tester.pump(AppMotion.move ~/ 4);
    expect(width(tester), inExclusiveRange(100, 200));
    await tester.pumpAndSettle();
    expect(width(tester), 200);
  });

  testWidgets('nothing moves for somebody who wants less motion', (
    tester,
  ) async {
    await pumpBox(tester, reducesMotion: true);
    await pumpBox(tester, reducesMotion: true, isDark: true);
    await tester.pump();

    await pumpBox(tester, reducesMotion: true, isDark: true, width: 200);
    expect(width(tester), 200);
  });

  testWidgets('can go in the frame in which the theme changes', (
    tester,
  ) async {
    await pumpBox(tester);
    await pumpBox(tester, isDark: true);
    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });
}

/// A box in the colour of the page that is wider with larger text.
class _Box extends StatelessWidget {
  const _Box({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: AppMotion.of(context, AppMotion.move),
    width: width * AppTextStyles.scaleOf(context),
    height: 20,
    decoration: BoxDecoration(color: AppPalette.of(context).page),
  );
}
