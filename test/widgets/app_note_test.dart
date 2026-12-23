import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_inline_banner.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';
import 'package:make_it_sound_natural/widgets/app_state_sign.dart';

void main() {
  const palette = AppPalette.light;

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double width = 720,
    double menuFontSize = 14,
    TextDirection textDirection = TextDirection.ltr,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(menuFontSize: menuFontSize),
      home: Directionality(
        textDirection: textDirection,
        child: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: width, child: child),
          ),
        ),
      ),
    ),
  );

  Widget button(String label) =>
      FilledButton(onPressed: () {}, child: Text(label));

  Color? fillOf(WidgetTester tester) {
    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.byType(AppNote),
            matching: find.byWidgetPredicate(
              (widget) => widget is Container && widget.decoration != null,
            ),
          )
          .first,
    );
    return (box.decoration! as BoxDecoration).color;
  }

  testWidgets('its words, its fill, and its buttons have one colour', (
    tester,
  ) async {
    await pump(
      tester,
      AppNote(
        hue: palette.pink,
        title: 'OpenAI',
        message: 'API key required for corrections',
        actions: [button('Set API key')],
      ),
    );

    expect(fillOf(tester), palette.pink.field);
    for (final text in ['OpenAI', 'API key required for corrections']) {
      expect(
        tester.widget<Text>(find.text(text)).style!.color,
        palette.pink.ink,
      );
    }
    final context = tester.element(find.byType(FilledButton));
    expect(AppHueScope.of(context), palette.pink);
    expect(find.byType(AppStateSign), findsNothing);
  });

  testWidgets('its buttons stand beside the words, or below them', (
    tester,
  ) async {
    final note = AppNote(
      hue: palette.pink,
      message: 'Application will turn on after Screen Recording is granted.',
      actions: [button('Open settings')],
    );
    final words = find.textContaining('Application will');
    await pump(tester, note);
    expect(tester.getRect(find.byType(FilledButton)).right, 720 - 16);
    expect(tester.getTopLeft(words).dx, 20);
    expect(
      tester.getCenter(find.byType(FilledButton)).dy,
      closeTo(tester.getCenter(words).dy, 0.5),
    );

    await pump(tester, note, width: 360);
    expect(tester.getTopLeft(find.byType(FilledButton)).dx, 20);
    expect(
      tester.getTopLeft(find.byType(FilledButton)).dy,
      tester.getBottomLeft(words).dy + 12,
    );

    await pump(tester, note, width: 360, textDirection: TextDirection.rtl);
    expect(tester.getTopRight(find.byType(FilledButton)).dx, 340);
  });

  testWidgets('a sign stands before the words', (tester) async {
    await pump(
      tester,
      AppNote(
        hue: palette.red,
        message: 'The provider rejected your API key.',
        sign: AppMarkPose.error,
      ),
    );

    final sign = tester.widget<AppStateSign>(find.byType(AppStateSign));
    expect(sign.pose, AppMarkPose.error);
    expect(sign.hue, palette.red);
    expect(tester.getRect(find.byType(AppStateSign)).left, 16);
    expect(tester.getRect(find.byType(AppStateSign)).width, 40);
    expect(tester.getTopLeft(find.textContaining('The provider')).dx, 74);
  });

  testWidgets('screen readers read out what was refused', (tester) async {
    Finder live() => find.byWidgetPredicate(
      (widget) =>
          widget is Semantics && (widget.properties.liveRegion ?? false),
    );
    await pump(tester, AppNote(hue: palette.red, message: 'Refused'));
    expect(live(), findsOneWidget);

    await pump(tester, AppNote(hue: palette.pink, message: 'Missing'));
    expect(live(), findsNothing);
  });

  testWidgets('long words fit into a small room with large letters', (
    tester,
  ) async {
    for (final width in [320.0, 480.0, 640.0]) {
      await pump(
        tester,
        AppNote(
          hue: palette.red,
          sign: AppMarkPose.error,
          title: 'Authentifizierungsfehler',
          message:
              'Der Modus wird aktiviert, sobald die Berechtigung zur '
              'Bildschirmaufzeichnung erteilt ist.',
          actions: [button('Berechtigung erteilen'), button('Wiederholen')],
        ),
        width: width,
        menuFontSize: 20,
      );

      expect(tester.takeException(), isNull, reason: 'in $width');
    }
  });

  testWidgets('an AppInlineBanner is a note in the colour of its kind', (
    tester,
  ) async {
    Future<AppNote> pumpBanner(AppInlineBannerKind kind) async {
      await pump(
        tester,
        AppInlineBanner(
          icon: Icons.key,
          kind: kind,
          title: 'Title',
          message: 'Message',
          actions: [button('Help')],
        ),
      );
      return tester.widget(find.byType(AppNote));
    }

    final missing = await pumpBanner(AppInlineBannerKind.warning);
    expect(missing.hue, palette.pink);
    expect(missing.sign, isNull);

    final refused = await pumpBanner(AppInlineBannerKind.error);
    expect(refused.hue, palette.red);
    expect(refused.sign, AppMarkPose.error);
    for (final text in ['Title', 'Message', 'Help']) {
      expect(find.text(text), findsOneWidget);
    }
  });
}
