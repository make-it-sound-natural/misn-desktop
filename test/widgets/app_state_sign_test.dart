import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_mark_theme.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';

void main() {
  // The same themes in every frame, or the app would blend one into the other.
  final light = AppTheme.light(menuFontSize: 14);
  final dark = AppTheme.dark(menuFontSize: 14);

  Future<void> pump(
    WidgetTester tester,
    AppMarkPose pose, {
    AppHue? hue,
    double size = 48,
    bool isDark = false,
    bool isCalm = false,
  }) => tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(disableAnimations: isCalm),
      child: MaterialApp(
        theme: isDark ? dark : light,
        home: AppHueScope(
          hue: (isDark ? AppPalette.dark : AppPalette.light).green,
          child: Center(
            child: AppStateSign(pose: pose, hue: hue, size: size),
          ),
        ),
      ),
    ),
  );

  AppMark markOf(WidgetTester tester) => tester.widget(find.byType(AppMark));

  testWidgets('has the colours of the logo, and one colour for a result', (
    tester,
  ) async {
    for (final palette in [AppPalette.light, AppPalette.dark]) {
      final expected = {
        (AppMarkPose.success, null): palette.green.line,
        (AppMarkPose.success, palette.orange): palette.orange.line,
        (AppMarkPose.error, palette.red): palette.ring.first,
        (AppMarkPose.error, null): palette.ring.first,
        // Something is missing, nothing has failed.
        (AppMarkPose.error, palette.pink): palette.pink.line,
        (AppMarkPose.cancelled, null): palette.grey,
        (AppMarkPose.off, null): palette.grey,
      };
      for (final MapEntry(key: (pose, hue), value: tint) in expected.entries) {
        await tester.pumpWidget(const SizedBox());
        await pump(
          tester,
          pose,
          hue: hue,
          isDark: palette.isDark,
        );

        final colors = markOf(tester).colors;
        expect(colors.tint, tint, reason: '${pose.name}, $hue');
        expect(colors.arcs, palette.ring);
        expect(colors.wave, palette.ink);
      }
    }
  });

  testWidgets('keeps the colour of a result while it turns back', (
    tester,
  ) async {
    final green = AppPalette.light.green.line;
    await pump(tester, AppMarkPose.success);
    expect(markOf(tester).colors.tint, green);

    await pump(tester, AppMarkPose.rest);
    await tester.pump(const Duration(milliseconds: 50));
    expect(markOf(tester).pose, AppMarkPose.rest);
    expect(markOf(tester).colors.tint, green);

    await pump(tester, AppMarkPose.running);
    await tester.pump(const Duration(milliseconds: 50));
    expect(markOf(tester).colors.tint, green);
  });

  testWidgets('one result turns into another without a jump of the colour', (
    tester,
  ) async {
    const palette = AppPalette.light;
    await pump(tester, AppMarkPose.error, hue: palette.pink);
    await pump(tester, AppMarkPose.success);
    await tester.pump(const Duration(milliseconds: 70));
    final between = markOf(tester).colors.tint;
    expect(between, isNot(palette.pink.line));
    expect(between, isNot(palette.green.line));

    await tester.pumpAndSettle();
    expect(markOf(tester).colors.tint, palette.green.line);
  });

  testWidgets('has its new colour at once when motion is reduced', (
    tester,
  ) async {
    const palette = AppPalette.light;
    await pump(tester, AppMarkPose.error, hue: palette.pink, isCalm: true);
    await pump(tester, AppMarkPose.success, isCalm: true);

    expect(markOf(tester).colors.tint, palette.green.line);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('has the size that is asked for and is silent', (tester) async {
    await pump(tester, AppMarkPose.success, size: 40);

    expect(tester.getSize(find.byType(AppStateSign)), const Size.square(40));
    expect(
      find.descendant(
        of: find.byType(AppStateSign),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a mark takes other colours for its wave and its tint', (
    tester,
  ) async {
    late AppMarkColors colors;
    await tester.pumpWidget(
      MaterialApp(
        theme: light,
        home: Builder(
          builder: (context) {
            colors = AppMarkTheme.colorsOf(
              context,
              tint: Colors.teal,
              wave: Colors.white,
            );
            return const SizedBox();
          },
        ),
      ),
    );

    expect(colors.tint, Colors.teal);
    expect(colors.wave, Colors.white);
    expect(colors.arcs, AppPalette.light.ring);
  });
}
