import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';

void main() {
  const palette = AppPalette.light;
  const control = Key('control');

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    double width = 720,
    double menuFontSize = 14,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: menuFontSize),
        home: Directionality(
          textDirection: textDirection,
          child: Material(
            child: AppHueScope(
              hue: palette.purple,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, child: child),
              ),
            ),
          ),
        ),
      ),
    );
    // Another font size of the theme comes in with a movement.
    await tester.pumpAndSettle();
  }

  group('AppSettingsRow', () {
    const row = AppSettingsRow(
      title: 'Automatic checks',
      subtitle: 'Check for updates on launch',
      trailing: SizedBox(key: control, width: 58, height: 34),
    );

    testWidgets('the control stands at the end of the row', (tester) async {
      await pump(tester, row);

      final box = tester.getRect(find.byKey(control));
      expect(box.right, 720);
      expect(box.center.dy, tester.getCenter(find.byType(AppSettingsRow)).dy);
      expect(tester.getTopLeft(find.text('Automatic checks')).dx, 0);
    });

    testWidgets('the control stands below when there is too little room', (
      tester,
    ) async {
      await pump(tester, row, width: 310);

      final box = tester.getRect(find.byKey(control));
      expect(box.left, 0);
      expect(
        box.top,
        tester.getBottomLeft(find.text('Check for updates on launch')).dy + 14,
      );
    });

    testWidgets('larger letters need more room before the control goes below', (
      tester,
    ) async {
      await pump(tester, row, width: 400);
      expect(tester.getRect(find.byKey(control)).right, 400);

      await pump(tester, row, width: 400, menuFontSize: 20);
      expect(tester.getRect(find.byKey(control)).left, 0);
    });

    testWidgets('a wide control fills the row below the words', (tester) async {
      await pump(
        tester,
        const AppSettingsRow(
          title: 'Reasoning effort',
          isWide: true,
          trailing: SizedBox(key: control, height: 46),
        ),
      );

      expect(tester.getSize(find.byKey(control)), const Size(720, 46));
      expect(
        tester.getTopLeft(find.byKey(control)).dy,
        tester.getBottomLeft(find.text('Reasoning effort')).dy + 14,
      );
    });

    testWidgets('a control with a width keeps it beside the words only', (
      tester,
    ) async {
      const row = AppSettingsRow(
        title: 'Model',
        trailingWidth: 370,
        trailing: SizedBox(key: control, height: 44),
      );
      await pump(tester, row);
      expect(tester.getSize(find.byKey(control)).width, 370);
      expect(tester.getRect(find.byKey(control)).right, 720);

      await pump(tester, row, width: 600);
      expect(tester.getSize(find.byKey(control)).width, 600);
    });

    testWidgets('a sign stands before the words, also from right to left', (
      tester,
    ) async {
      const row = AppSettingsRow(
        title: 'Up to date',
        leading: SizedBox(key: control, width: 48, height: 48),
      );
      await pump(tester, row);
      expect(tester.getTopLeft(find.byKey(control)), const Offset(0, 20));
      expect(tester.getTopLeft(find.text('Up to date')).dx, 66);

      await pump(tester, row, textDirection: TextDirection.rtl);
      expect(tester.getTopRight(find.byKey(control)).dx, 720);
      expect(tester.getTopRight(find.text('Up to date')).dx, 720 - 66);
    });

    testWidgets('long words wrap and never reach over the row', (
      tester,
    ) async {
      for (final width in [240.0, 300.0, 480.0, 720.0]) {
        await pump(
          tester,
          const AppSettingsRow(
            title: 'Automatische Benachrichtigungseinstellungen',
            subtitle:
                'Datenschutzfreundliche Aufzeichnungen der letzten zwanzig '
                'Umformulierungsanfragen auf diesem Rechner',
            leading: SizedBox(width: 48, height: 48),
            trailing: SizedBox(key: control, width: 230, height: 34),
          ),
          width: width,
          menuFontSize: 20,
        );

        expect(tester.takeException(), isNull, reason: 'in $width');
        for (final element in [
          find.byKey(control),
          find.textContaining('Automatische'),
          find.textContaining('Aufzeichnungen'),
        ]) {
          expect(tester.getRect(element).right, lessThanOrEqualTo(width));
        }
      }
    });

    testWidgets('a rich title and a rich note win over the plain ones', (
      tester,
    ) async {
      await pump(
        tester,
        const AppSettingsRow(
          title: 'gpt-5',
          titleWidget: Text('gpt-5 mini'),
          subtitle: 'plain',
          subtitleWidget: Text('rich'),
        ),
      );

      expect(find.text('gpt-5 mini'), findsOneWidget);
      expect(find.text('gpt-5'), findsNothing);
      expect(find.text('rich'), findsOneWidget);
      expect(find.text('plain'), findsNothing);
      final note = tester.element(find.text('rich'));
      expect(DefaultTextStyle.of(note).style.color, palette.dim);
    });

    testWidgets('screen readers say a live row again when it changes', (
      tester,
    ) async {
      Future<void> pumpState(String title) => pump(
        tester,
        AppSettingsRow(title: title, subtitle: 'Just now', isLive: true),
      );
      await pumpState('Checking');
      expect(
        tester.getSemantics(find.text('Checking')),
        matchesSemantics(label: 'Checking\nJust now', isLiveRegion: true),
      );

      await pumpState('Up to date');
      expect(
        tester.getSemantics(find.text('Up to date')),
        matchesSemantics(label: 'Up to date\nJust now', isLiveRegion: true),
      );
    });

    testWidgets('keeps the height that a caller asks for', (tester) async {
      await pump(tester, const AppSettingsRow(title: 'Build', minHeight: 120));

      expect(tester.getSize(find.byType(AppSettingsRow)).height, 120);
    });
  });

  group('AppSettingsRow as a link', () {
    var taps = 0;
    setUp(() => taps = 0);

    Future<void> pumpLink(WidgetTester tester) => pump(
      tester,
      AppSettingsRow(
        title: "What's new",
        subtitle: 'Releases on GitHub',
        trailing: const SizedBox(key: control, width: 18, height: 18),
        onTap: () => taps++,
      ),
    );

    testWidgets('takes a click anywhere', (tester) async {
      await pumpLink(tester);

      await tester.tapAt(tester.getCenter(find.byType(AppSettingsRow)));
      await tester.tap(find.text('Releases on GitHub'));
      expect(taps, 2);
    });

    testWidgets('works with the keyboard', (tester) async {
      await pumpLink(tester);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(taps, 2);
    });

    testWidgets('is one button for screen readers', (tester) async {
      await pumpLink(tester);

      expect(
        tester.getSemantics(find.byType(AppSettingsRow)),
        containsSemantics(
          label: "What's new\nReleases on GitHub",
          isButton: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('takes the colour of the page under the pointer and stays '
        'where it is', (tester) async {
      await pumpLink(tester);
      Color? colorOf() =>
          tester.widget<Text>(find.text("What's new")).style!.color;
      final place = tester.getRect(find.text("What's new"));
      expect(colorOf(), palette.ink);

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.addPointer(location: const Offset(200, 20));
      await tester.pumpAndSettle();

      expect(colorOf(), palette.purple.ink);
      expect(tester.getRect(find.text("What's new")), place);

      await mouse.moveTo(const Offset(200, 500));
      await tester.pumpAndSettle();
      expect(colorOf(), palette.ink);
    });

    testWidgets('is high enough for a click without a note', (tester) async {
      await pump(tester, AppSettingsRow(title: 'License', onTap: () {}));

      expect(tester.getSize(find.byType(AppSettingsRow)).height, 52);
    });
  });

  group('AppSettingsSection', () {
    testWidgets('stands on the page without a frame', (tester) async {
      await pump(
        tester,
        const AppSettingsSection(
          title: 'Links',
          subtitle: 'They open in the browser',
          children: [
            AppSettingsRow(title: 'One'),
            AppSettingsDivider(),
            AppSettingsRow(title: 'Two'),
          ],
        ),
      );

      for (final text in ['Links', 'They open in the browser', 'One', 'Two']) {
        expect(tester.getTopLeft(find.text(text)).dx, 0, reason: text);
      }
      expect(tester.getSize(find.byType(AppSettingsDivider)).height, 1);
      expect(tester.getSize(find.byType(AppSettingsDivider)).width, 720);
      expect(
        find.descendant(
          of: find.byType(AppSettingsSection),
          matching: find.byType(DecoratedBox),
        ),
        findsOneWidget, // the line itself
      );
    });
  });

  testWidgets('lines of a note stay short enough to read', (tester) async {
    await pump(
      tester,
      AppSettingsNote(child: Text('word ' * 60)),
      width: 1200,
    );

    expect(tester.getSize(find.byType(Text)).width, lessThanOrEqualTo(46 * 14));
    expect(tester.getSize(find.byType(Text)).height, greaterThan(20));
  });
}
