import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_panel.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

import 'dialog_harness.dart';

const _question =
    'Everything that belongs to it goes away with it, and nothing '
    'brings it back later.';

void main() {
  final panel = find.byType(AppDialogPanel);

  void openNote(
    BuildContext context, {
    AppHue? hue,
    bool barrierDismissible = true,
    bool canPop = true,
  }) => unawaited(
    showAppDialog<void>(
      context: context,
      hue: hue,
      barrierDismissible: barrierDismissible,
      builder: (context) => AppDialogShell(
        title: 'Note',
        content: PopScope(canPop: canPop, child: const Text('words')),
        actions: [
          OutlinedButton(
            onPressed: () => openNote(context),
            child: const Text('next'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('close'),
          ),
        ],
      ),
    ),
  );

  double opacityOfPanel(WidgetTester tester) => tester
      .widget<Opacity>(
        find.ancestor(of: panel, matching: find.byType(Opacity)).first,
      )
      .opacity;

  testWidgets('a dialog comes softly and leaves faster', (tester) async {
    await pumpDialogPage(tester, onOpen: openNote);
    await tester.tap(find.text('open'));
    await tester.pump();

    expect(opacityOfPanel(tester), 0);
    expect(tester.getSize(panel).width, 480);
    expect(tester.getRect(panel).width, closeTo(480 * 0.96, 0.01));
    expect(veilsOf(tester).single.a, 0);

    await tester.pump(const Duration(milliseconds: 60));
    expect(opacityOfPanel(tester), inExclusiveRange(0, 1));

    await tester.pump(const Duration(milliseconds: 121));
    expect(opacityOfPanel(tester), 1);
    expect(tester.getRect(panel).width, 480);
    expect(tester.hasRunningAnimations, isFalse);

    await tester.tap(find.text('close'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(opacityOfPanel(tester), inExclusiveRange(0, 0.5));
    await tester.pump(const Duration(milliseconds: 71));
    expect(panel, findsNothing);
    expect(veilsOf(tester), isEmpty);
  });

  testWidgets('a dialog that is still coming leaves from where it is', (
    tester,
  ) async {
    await pumpDialogPage(tester, onOpen: openNote);
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    final opacity = opacityOfPanel(tester);
    final veil = veilsOf(tester).single;

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();

    expect(opacityOfPanel(tester), closeTo(opacity, 0.001));
    expect(veilsOf(tester).single.a, closeTo(veil.a, 0.001));
    await tester.pump(const Duration(milliseconds: 131));
    expect(panel, findsNothing);
  });

  for (final isDark in [false, true]) {
    final palette = isDark ? AppPalette.dark : AppPalette.light;
    final name = isDark ? 'dark' : 'light';

    testWidgets('the $name veil has the colour of the place that opens it', (
      tester,
    ) async {
      await pumpDialogPage(
        tester,
        onOpen: openNote,
        hue: (palette) => palette.green,
        isDark: isDark,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(
        veilsOf(tester).single,
        isSameColorAs(AppTheme.veilOf(palette, palette.green)),
      );
      expect(
        AppHueScope.of(tester.element(find.text('words'))),
        palette.onRaised(palette.green),
      );

      // A dialog that is opened from there has the same colour again.
      await tester.tap(find.text('next'));
      await tester.pumpAndSettle();
      expect(
        veilsOf(tester).single,
        isSameColorAs(AppTheme.veilOf(palette, palette.green)),
      );
      expect(
        AppHueScope.of(tester.element(find.text('words'))),
        palette.onRaised(palette.green),
      );
    });
  }

  testWidgets('a dialog can have a colour of its own', (tester) async {
    const palette = AppPalette.light;
    await pumpDialogPage(
      tester,
      onOpen: (context) => openNote(context, hue: palette.pink),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      veilsOf(tester).single,
      isSameColorAs(AppTheme.veilOf(palette, palette.pink)),
    );
  });

  testWidgets('an open dialog follows when macOS turns dark', (tester) async {
    const palette = AppPalette.dark;
    Future<void> show({required bool isDark}) => pumpDialogPage(
      tester,
      onOpen: openNote,
      hue: (palette) => palette.purple,
      isDark: isDark,
    );
    await show(isDark: false);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await show(isDark: true);
    await tester.pumpAndSettle();

    expect(
      veilsOf(tester).single,
      isSameColorAs(AppTheme.veilOf(palette, palette.purple)),
    );
    expect(
      AppHueScope.of(tester.element(find.text('words'))),
      palette.onRaised(palette.purple),
    );
  });

  group('a press beside the dialog', () {
    testWidgets('closes it before the button is released', (tester) async {
      await pumpDialogPage(tester, onOpen: openNote);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final press = await tester.startGesture(const Offset(20, 300));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      await press.up();
    });

    testWidgets('does nothing when the caller forbids it', (tester) async {
      await pumpDialogPage(
        tester,
        onOpen: (context) => openNote(context, barrierDismissible: false),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });

    testWidgets('does nothing when the content says no', (tester) async {
      await pumpDialogPage(
        tester,
        onOpen: (context) => openNote(context, canPop: false),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });

    testWidgets('reaches the page as soon as the dialog leaves', (
      tester,
    ) async {
      var opened = 0;
      await pumpDialogPage(
        tester,
        onOpen: (context) {
          opened++;
          openNote(context);
        },
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();

      await tester.tapAt(tester.getCenter(find.text('open')));
      expect(opened, 2);
      await tester.pumpAndSettle();
    });
  });

  group('the keyboard focus', () {
    testWidgets('stays inside and returns to where it was', (tester) async {
      await pumpDialogPage(tester, onOpen: openNote);
      final opener = Focus.of(tester.element(find.text('open')))
        ..requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(opener.hasFocus, isFalse);

      final next = Focus.of(tester.element(find.text('next')));
      final close = Focus.of(tester.element(find.text('close')));
      for (final expected in [next, close, next, close]) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expect(expected.hasPrimaryFocus, isTrue);
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(opener.hasPrimaryFocus, isTrue);
    });
  });

  group('a dialog in the place of another one', () {
    const palette = AppPalette.light;
    final green = AppTheme.veilOf(palette, palette.green);
    final red = AppTheme.veilOf(palette, palette.red);

    void openSecond(BuildContext context) => unawaited(
      showAppDialog<void>(
        context: context,
        hue: palette.red,
        builder: (context) => AppDialogShell(
          title: 'Second',
          content: const Text(_question),
          actions: [
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('back'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context)
                ..pop()
                ..pop(),
              child: const Text('close both'),
            ),
          ],
        ),
      ),
    );

    void openFirst(BuildContext page) => unawaited(
      showAppDialog<void>(
        context: page,
        builder: (context) => AppDialogShell(
          title: 'First',
          compact: false,
          content: const SizedBox(height: 300, child: TextField()),
          actions: [
            OutlinedButton(
              onPressed: () => openSecond(context),
              child: const Text('over it'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(context).pop();
                openSecond(page);
              },
              child: const Text('after it'),
            ),
          ],
        ),
      ),
    );

    Future<void> showFirst(
      WidgetTester tester, {
      bool reducesMotion = false,
    }) async {
      await pumpDialogPage(
        tester,
        onOpen: openFirst,
        hue: (palette) => palette.green,
        reducesMotion: reducesMotion,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    double opacityOfContent(WidgetTester tester) => tester
        .widget<Opacity>(
          find.descendant(of: panel, matching: find.byType(Opacity)).first,
        )
        .opacity;

    for (final way in ['over it', 'after it']) {
      testWidgets('that opens $way grows out of its panel', (tester) async {
        await showFirst(tester);
        final before = tester.getRect(panel);
        await tester.tap(find.text(way));
        await tester.pump();

        expect(find.text('First'), findsNothing);
        expect(tester.getRect(panel), before);
        expect(opacityOfPanel(tester), 1);
        expect(opacityOfContent(tester), 0);
        expect(veilsOf(tester).single, isSameColorAs(green));

        final words = tester.getSize(find.text(_question));
        var last = before;
        for (var time = 20; time <= 200; time += 20) {
          await tester.pump(const Duration(milliseconds: 20));
          final rect = tester.getRect(panel);
          expect(rect.center, before.center);
          expect(rect.width, lessThan(last.width));
          expect(rect.height, lessThan(last.height));
          expect(veilsOf(tester).single.a, closeTo(green.a, 0.001));
          expect(tester.getSize(find.text(_question)), words);
          last = rect;
        }
        await tester.pump(const Duration(milliseconds: 41));
        expect(tester.getRect(panel), last);
        expect(last.width, 480);
        expect(opacityOfContent(tester), 1);
        expect(veilsOf(tester).single, isSameColorAs(red));
        expect(tester.hasRunningAnimations, isFalse);
      });
    }

    testWidgets('cuts off what does not fit yet', (tester) async {
      await showFirst(tester);
      final full = tester.getSize(panel);
      await tester.tap(find.text('over it'));
      await tester.pumpAndSettle();
      final small = tester.getSize(panel);
      await tester.tap(find.text('back'));
      await tester.pump();

      expect(find.text('Second'), findsNothing);
      expect(
        panel,
        paints..clipRRect(
          rrect: RRect.fromRectAndRadius(
            Offset.zero & small,
            const Radius.circular(30),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(panel), full);
      expect(panel, isNot(paints..clipRRect()));
      expect(veilsOf(tester).single, isSameColorAs(green));
    });

    testWidgets('leaves everything as it was when it closes', (tester) async {
      await showFirst(tester);
      await tester.enterText(find.byType(TextField), 'half a word');
      await tester.tap(find.text('over it'));
      await tester.pumpAndSettle();
      expect(find.text('half a word'), findsNothing);
      expect(
        find.text('half a word', skipOffstage: false),
        findsOneWidget,
      );

      await tester.tap(find.text('back'));
      await tester.pumpAndSettle();
      expect(find.text('half a word'), findsOneWidget);
    });

    testWidgets('gives the focus back to the control that had it', (
      tester,
    ) async {
      await showFirst(tester);
      final opener = Focus.of(tester.element(find.text('over it')))
        ..requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();

      expect(opener.hasPrimaryFocus, isTrue);
    });

    testWidgets('gives the focus to the field after the use of a mouse', (
      tester,
    ) async {
      const mouse = PointerDeviceKind.mouse;
      await showFirst(tester);
      await tester.tap(find.text('over it'), kind: mouse);
      await tester.pumpAndSettle();
      await tester.tap(find.text('back'), kind: mouse);
      await tester.pumpAndSettle();

      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(field.focusNode.hasPrimaryFocus, isTrue);
    });

    testWidgets('closes together with it, which is not seen again', (
      tester,
    ) async {
      await showFirst(tester);
      await tester.tap(find.text('over it'));
      await tester.pumpAndSettle();
      final size = tester.getSize(panel);
      await tester.tap(find.text('close both'));

      for (var time = 0; time < 130; time += 10) {
        await tester.pump(const Duration(milliseconds: 10));
        expect(find.text('First'), findsNothing);
        expect(tester.getSize(panel), size);
      }
      await tester.pump(const Duration(milliseconds: 11));
      expect(panel, findsNothing);
      expect(find.text('First', skipOffstage: false), findsNothing);
    });

    testWidgets('replaces the one above, and the one below stays hidden', (
      tester,
    ) async {
      await showFirst(tester);
      await tester.tap(find.text('over it'));
      await tester.pumpAndSettle();
      final before = tester.getRect(panel);

      Navigator.of(tester.element(find.text('Second'))).pop();
      openNote(tester.element(find.text('open')));
      await tester.pump();
      expect(tester.getRect(panel), before);
      for (var time = 0; time < 260; time += 20) {
        expect(find.text('Note'), findsOneWidget);
        expect(find.text('First'), findsNothing);
        expect(find.text('Second'), findsNothing);
        await tester.pump(const Duration(milliseconds: 20));
      }

      await tester.tap(find.text('close'));
      await tester.pumpAndSettle();
      expect(find.text('First'), findsOneWidget);
    });

    testWidgets('comes back when the two above it close at once', (
      tester,
    ) async {
      await showFirst(tester);
      final first = tester.getSize(panel);
      final page = tester.element(find.text('open', skipOffstage: false));
      openNote(page);
      await tester.pumpAndSettle();
      openSecond(page);
      await tester.pumpAndSettle();
      final last = tester.getSize(panel);

      Navigator.of(page)
        ..pop()
        ..pop();
      await tester.pump();
      expect(find.text('First'), findsOneWidget);
      expect(tester.getSize(panel), last);
      expect(veilsOf(tester).single, isSameColorAs(red));

      await tester.pumpAndSettle();
      expect(tester.getSize(panel), first);
      expect(veilsOf(tester).single, isSameColorAs(green));
    });

    testWidgets('comes back from below a dialog of another kind', (
      tester,
    ) async {
      await showFirst(tester);
      final page = tester.element(find.text('open', skipOffstage: false));
      unawaited(
        showDialog<void>(
          context: page,
          builder: (_) => const AlertDialog(title: Text('Plain')),
        ),
      );
      await tester.pumpAndSettle();
      openSecond(page);
      await tester.pumpAndSettle();
      Navigator.of(page).pop();
      await tester.pumpAndSettle();
      Navigator.of(page).pop();
      await tester.pumpAndSettle();

      expect(find.text('First'), findsOneWidget);
    });

    testWidgets('does not flicker when it comes a little later', (
      tester,
    ) async {
      await showFirst(tester);
      final page = tester.element(find.text('open', skipOffstage: false));
      Navigator.of(page).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      final opacity = opacityOfPanel(tester);
      final veil = veilsOf(tester).single;
      expect(opacity, inExclusiveRange(0, 1));

      openSecond(page);
      await tester.pump();
      expect(opacityOfPanel(tester), closeTo(opacity, 0.001));
      expect(veilsOf(tester).single, isSameColorAs(veil));
      await tester.pumpAndSettle();
      expect(opacityOfPanel(tester), 1);
      expect(veilsOf(tester).single, isSameColorAs(red));
    });

    testWidgets('may close before it was ever drawn', (tester) async {
      await showFirst(tester, reducesMotion: true);
      final page = tester.element(find.text('open', skipOffstage: false));
      openSecond(page);
      Navigator.of(page).pop();
      await tester.pump();

      expect(find.text('First'), findsOneWidget);
      expect(veilsOf(tester).single, isSameColorAs(green));
    });

    testWidgets('is there at once when macOS asks for less motion', (
      tester,
    ) async {
      await showFirst(tester, reducesMotion: true);
      final first = tester.getSize(panel);
      await tester.tap(find.text('over it'));
      await tester.pump();
      expect(tester.getSize(panel).width, 480);
      expect(opacityOfPanel(tester), 1);
      expect(opacityOfContent(tester), 1);
      expect(veilsOf(tester).single, isSameColorAs(red));

      await tester.tap(find.text('back'));
      await tester.pump();
      expect(tester.getSize(panel), first);
      expect(veilsOf(tester).single, isSameColorAs(green));

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(panel, findsNothing);
      expect(veilsOf(tester), isEmpty);
    });
  });
}
