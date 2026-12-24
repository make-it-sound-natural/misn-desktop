import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/constants/method_channel_methods.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';

void main() {
  // The same theme in every frame, or the app would blend one into the other.
  final theme = AppTheme.light(menuFontSize: 14);

  Future<void> pump(
    WidgetTester tester, {
    double width = 1000,
    bool isTurned = false,
    bool isCalm = false,
    TextDirection textDirection = TextDirection.ltr,
    int rows = 30,
    Key? key,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = Size(width, 600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(disableAnimations: isCalm),
        child: MaterialApp(
          theme: theme,
          home: Directionality(
            textDirection: textDirection,
            child: Material(
              child: AppSettingsPage(
                key: key,
                title: 'Shortcuts',
                note: 'They work in every app',
                isTurned: isTurned,
                children: [
                  for (var i = 0; i < rows; i++)
                    AppSettingsRow(title: 'Row $i', subtitle: 'Explanation'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('its rows stand in a column in the middle', (tester) async {
    await pump(tester, width: 1200);
    expect(tester.getRect(find.byType(AppSettingsRow).first).left, 240);
    expect(tester.getRect(find.byType(AppSettingsRow).first).width, 720);
    expect(tester.getTopLeft(find.text('Shortcuts')), const Offset(240, 53));

    await pump(tester, width: 700);
    expect(tester.getRect(find.byType(AppSettingsRow).first).left, 32);
    expect(tester.getRect(find.byType(AppSettingsRow).first).width, 636);
  });

  testWidgets('title, note, and rows have their distances', (tester) async {
    await pump(tester);

    final title = tester.getRect(find.text('Shortcuts'));
    final note = tester.getRect(find.text('They work in every app'));
    expect(title.height, 35);
    expect(note.top, title.bottom + 4);
    expect(
      tester.getTopLeft(find.byType(AppSettingsRow).first).dy,
      note.bottom + 14,
    );
    expect(
      tester.getSemantics(find.text('Shortcuts')),
      matchesSemantics(label: 'Shortcuts', isHeader: true),
    );
  });

  testWidgets('its top moves the window from edge to edge, its rows do not', (
    tester,
  ) async {
    const channel = MethodChannel(MethodChannelMethods.windowChannelName);
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pump(tester, width: 1200);

    Future<List<String>> dragFrom(Offset place) async {
      calls.clear();
      final gesture = await tester.startGesture(
        place,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveBy(const Offset(9, 9));
      await gesture.up();
      return calls;
    }

    final title = tester.getRect(find.text('Shortcuts'));
    final firstRow = tester.getRect(find.byType(AppSettingsRow).first);
    const moved = [MethodChannelMethods.startWindowDrag];
    expect(await dragFrom(const Offset(2, 2)), moved);
    expect(await dragFrom(title.center), moved);
    expect(await dragFrom(Offset(1190, firstRow.top - 3)), moved);
    expect(await dragFrom(firstRow.center), isEmpty);
  });

  testWidgets('all of it scrolls, and there is room below the last row', (
    tester,
  ) async {
    await pump(tester);

    await tester.dragUntilVisible(
      find.text('Row 29'),
      find.byType(AppSettingsPage),
      const Offset(0, -400),
    );
    await tester.drag(find.byType(AppSettingsPage), const Offset(0, -3000));
    await tester.pumpAndSettle();

    expect(tester.getBottomLeft(find.byType(AppSettingsRow).last).dy, 544);
    expect(tester.getBottomLeft(find.text('Shortcuts')).dy, isNegative);
  });

  testWidgets('starts on the right in a language from right to left', (
    tester,
  ) async {
    await pump(tester, textDirection: TextDirection.rtl);

    expect(tester.getTopRight(find.text('Shortcuts')).dx, 860);
    expect(tester.getTopRight(find.text('Row 0')).dx, 860);
    expect(tester.getTopRight(find.text('Shortcuts')).dy, 53);
  });

  testWidgets('from right to left it stays below the buttons of the window', (
    tester,
  ) async {
    const channel = MethodChannel(MethodChannelMethods.windowChannelName);
    final calls = <String>[];
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(channel, (call) async {
        calls.add(call.method);
        return null;
      });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final page = find.byType(SingleChildScrollView);

    await pump(tester, width: 732);
    expect(tester.getRect(page).top, 0);

    await pump(tester, width: 732, textDirection: TextDirection.rtl);
    expect(tester.getRect(page).top, 46);

    await tester.drag(page, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(45, 26), kind: PointerDeviceKind.mouse);
    expect(calls, [MethodChannelMethods.clickTitleBar]);
  });

  testWidgets('comes in when it takes the place of another page', (
    tester,
  ) async {
    double opacityOf() => tester
        .widget<Opacity>(
          find
              .descendant(
                of: find.byType(AppSettingsPage),
                matching: find.byType(Opacity),
              )
              .first,
        )
        .opacity;

    await pump(tester, isTurned: true, rows: 3);
    expect(opacityOf(), 0);
    expect(tester.getTopLeft(find.text('Shortcuts')).dy, 61);
    await tester.pump(const Duration(milliseconds: 60));
    expect(opacityOf(), inExclusiveRange(0, 1));
    await tester.pump(const Duration(milliseconds: 120));
    expect(opacityOf(), 1);
    expect(tester.getTopLeft(find.text('Shortcuts')).dy, 53);
  });

  testWidgets('is there at once when it opens or motion is reduced', (
    tester,
  ) async {
    await pump(tester, rows: 3, key: const Key('first'));
    expect(tester.getTopLeft(find.text('Shortcuts')).dy, 53);
    expect(tester.hasRunningAnimations, isFalse);

    await pump(
      tester,
      rows: 3,
      isTurned: true,
      isCalm: true,
      key: const Key('second'),
    );
    expect(tester.getTopLeft(find.text('Shortcuts')).dy, 53);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
