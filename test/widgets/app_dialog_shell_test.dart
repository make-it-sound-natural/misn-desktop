import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_panel.dart';
import 'package:make_it_sound_natural/widgets/app_dialog_shell.dart';
import 'package:make_it_sound_natural/widgets/app_field_box.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

import 'dialog_harness.dart';

void main() {
  final panel = find.byType(AppDialogPanel);

  Future<void> pumpDialog(
    WidgetTester tester,
    Widget dialog, {
    bool barrierDismissible = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(
                context: context,
                barrierDismissible: barrierDismissible,
                builder: (_) => dialog,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('pressing Enter twice opens one dialog', (tester) async {
    final results = <bool>[];
    await pumpDialogPage(
      tester,
      onOpen: (context) async => results.add(
        await showAppConfirmDialog(
          context: context,
          title: 'Sure?',
          message: const Text('body'),
          confirmLabel: 'Yes',
          cancelLabel: 'No',
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab, platform: 'macos');
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter, platform: 'macos');
    await tester.pumpAndSettle();
    expect(results, [false], reason: 'the second one does not open');

    await tester.tap(find.text('Yes'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(results, [false, true]);
  });

  testWidgets('renders title, subtitle, content and actions', (tester) async {
    await pumpDialog(
      tester,
      AppDialogShell(
        title: 'API Key',
        subtitle: 'OpenRouter · stored locally in the macOS Keychain',
        content: const Text('body'),
        actions: [
          OutlinedButton(onPressed: () {}, child: const Text('Cancel')),
          FilledButton(onPressed: () {}, child: const Text('Save')),
        ],
      ),
    );

    expect(find.text('API Key'), findsOneWidget);
    expect(
      tester.getSemantics(find.text('API Key')),
      containsSemantics(isHeader: true, namesRoute: true),
    );
    expect(
      find.text('OpenRouter · stored locally in the macOS Keychain'),
      findsOneWidget,
    );
    expect(find.text('body'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
  });

  testWidgets('Tab goes through all of the content before the buttons', (
    tester,
  ) async {
    await pumpDialog(
      tester,
      AppDialogShell(
        title: 'T',
        content: Column(
          children: [
            for (final words in ['first', 'last']) ...[
              const SizedBox(height: 700),
              TextButton(onPressed: () {}, child: Text(words)),
            ],
          ],
        ),
        actions: [TextButton(onPressed: () {}, child: const Text('Save'))],
      ),
    );

    final order = <String?>[];
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final button = find.ancestor(
        of: find.byWidget(FocusManager.instance.primaryFocus!.context!.widget),
        matching: find.byType(TextButton),
      );
      final words = find.descendant(of: button, matching: find.byType(Text));
      order.add(tester.widget<Text>(words).data);
    }

    expect(order, ['first', 'last', 'Save']);
  });

  testWidgets('Escape closes a dismissible shell', (tester) async {
    await pumpDialog(
      tester,
      const AppDialogShell(title: 'T', content: Text('body')),
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('body'), findsNothing);
  });

  testWidgets('Escape is ignored when the dialog opts out of dismissal', (
    tester,
  ) async {
    // A non-dismissible dialog must pair `dismissible: false` with
    // `barrierDismissible: false`, otherwise the modal route pops itself.
    await pumpDialog(
      tester,
      const AppDialogShell(
        title: 'T',
        content: Text('body'),
        dismissible: false,
      ),
      barrierDismissible: false,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('body'), findsOneWidget);
  });

  testWidgets('confirm dialog returns true only on the destructive action', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showAppConfirmDialog(
                  context: context,
                  title: 'Delete provider?',
                  message: const Text('tokenguard will be removed.'),
                  confirmLabel: 'Delete',
                  cancelLabel: 'Cancel',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('consent dialog returns true only when the user opts in', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result = await showAppConsentDialog(
                  context: context,
                  title: 'Send nearby text?',
                  message: 'Nearby text may include sensitive content.',
                  confirmLabel: 'Enable',
                  cancelLabel: 'Cancel',
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Enable'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  for (final isDark in [false, true]) {
    final palette = isDark ? AppPalette.dark : AppPalette.light;

    testWidgets(
      'a plain showDialog has the ${isDark ? 'dark' : 'light'} veil and panel',
      (tester) async {
        await pumpDialogPage(
          tester,
          isDark: isDark,
          onOpen: (context) => unawaited(
            showDialog<void>(
              context: context,
              builder: (_) => AppDialogShell(
                title: 'T',
                content: const Text('body'),
                actions: [
                  FilledButton(onPressed: () {}, child: const Text('Save')),
                ],
              ),
            ),
          ),
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        expect(
          veilsOf(tester).single,
          isSameColorAs(AppTheme.veilOf(palette, palette.neutral)),
        );
        expect(
          AppHueScope.of(tester.element(find.text('body'))),
          palette.onRaised(palette.neutral),
        );
        expect(tester.getSize(panel).width, 480);
        expect(tester.getSize(find.byType(FilledButton)).height, 42);
      },
    );
  }

  /// Opens [dialog] with `showAppDialog`.
  Future<void> openShell(
    WidgetTester tester,
    Widget dialog, {
    Size window = const Size(1180, 720),
    double menuFontSize = 14,
    Locale locale = const Locale('en'),
    bool barrierDismissible = true,
  }) async {
    await pumpDialogPage(
      tester,
      window: window,
      menuFontSize: menuFontSize,
      locale: locale,
      onOpen: (context) => unawaited(
        showAppDialog<void>(
          context: context,
          barrierDismissible: barrierDismissible,
          builder: (_) => dialog,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('a dialog that needs an answer stays open', (tester) async {
    await openShell(
      tester,
      const AppDialogShell(
        title: 'T',
        content: Text('body'),
        dismissible: false,
      ),
    );

    await tester.tapAt(const Offset(20, 300));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.text('body'), findsOneWidget);
  });

  testWidgets(
    'a dialog can need an answer for a while and the focus stays',
    (tester) async {
      final name = TextEditingController();
      addTearDown(name.dispose);
      final isBusy = ValueNotifier(false);
      addTearDown(isBusy.dispose);
      await openShell(
        tester,
        ValueListenableBuilder(
          valueListenable: isBusy,
          builder: (_, isBusy, _) => AppDialogShell(
            title: 'T',
            dismissible: !isBusy,
            content: AppFieldBox(label: 'name', controller: name),
          ),
        ),
      );
      await tester.tap(find.text('T'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      final focus = FocusManager.instance.primaryFocus;
      final field = tester.widget<EditableText>(find.byType(EditableText));
      expect(focus, isNot(field.focusNode));

      isBusy.value = true;
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, focus);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AppFieldBox), findsOneWidget);

      isBusy.value = false;
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, focus);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AppFieldBox), findsNothing);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  group('the keyboard focus', () {
    final fields = [TextEditingController(), TextEditingController()];

    AppDialogShell form({
      bool isFirstEnabled = true,
      bool secondAsks = false,
      bool buttonAsks = false,
    }) => AppDialogShell(
      title: 'T',
      content: Column(
        children: [
          AppFieldBox(
            label: 'one',
            controller: fields.first,
            enabled: isFirstEnabled,
          ),
          AppFieldBox(
            label: 'two',
            controller: fields.last,
            autofocus: secondAsks,
          ),
        ],
      ),
      actions: [
        OutlinedButton(
          autofocus: buttonAsks,
          onPressed: () {},
          child: const Text('Cancel'),
        ),
      ],
    );

    bool isTypingIn(WidgetTester tester, Finder field) =>
        tester.widget<EditableText>(field).focusNode.hasPrimaryFocus;

    testWidgets('is in the first field', (tester) async {
      await openShell(tester, form());

      expect(isTypingIn(tester, find.byType(EditableText).first), isTrue);
    });

    testWidgets('is in the first field that can be used', (tester) async {
      await openShell(tester, form(isFirstEnabled: false));

      expect(isTypingIn(tester, find.byType(EditableText).last), isTrue);
    });

    testWidgets('is in the field that asks for it', (tester) async {
      await openShell(tester, form(secondAsks: true));

      expect(isTypingIn(tester, find.byType(EditableText).last), isTrue);
    });

    testWidgets('is on the button that asks for it', (tester) async {
      await openShell(tester, form(buttonAsks: true));

      final button = Focus.of(tester.element(find.text('Cancel')));
      expect(button.hasPrimaryFocus, isTrue);
    });

    testWidgets('leaves a key that is held down to the field', (tester) async {
      await openShell(tester, form());

      await tester.sendKeyDownEvent(LogicalKeyboardKey.space);
      expect(
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.space),
        isFalse,
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.space);
    });

    // Without a click beside it only the dialog itself hears Escape.
    testWidgets('does not leave the dialog with a click on nothing', (
      tester,
    ) async {
      await openShell(tester, form(), barrierDismissible: false);

      await tester.tapAt(
        tester.getTopLeft(panel) + const Offset(10, 60),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      expect(isTypingIn(tester, find.byType(EditableText).first), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });

    testWidgets('does not leave the dialog with the control that had it', (
      tester,
    ) async {
      final isThere = ValueNotifier(true);
      addTearDown(isThere.dispose);
      await openShell(
        tester,
        AppDialogShell(
          title: 'T',
          content: ValueListenableBuilder(
            valueListenable: isThere,
            builder: (context, value, _) =>
                value ? const TextField() : const Text('body'),
          ),
        ),
        barrierDismissible: false,
      );
      isThere.value = false;
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });
  });

  group('the parts of the dialog', () {
    Widget tall() => AppDialogShell(
      title: 'T',
      content: const Column(
        children: [
          Text('first'),
          SizedBox(height: 900),
          Text('last'),
        ],
      ),
      actions: [
        FilledButton(onPressed: () {}, child: const Text('Save')),
      ],
    );

    ({Color above, Color below}) lines(WidgetTester tester) {
      final box = tester.widget<Container>(
        find.descendant(of: panel, matching: find.byType(Container)).first,
      );
      final border = (box.decoration! as BoxDecoration).border! as Border;
      return (above: border.top.color, below: border.bottom.color);
    }

    testWidgets('only the content scrolls, between hairlines', (tester) async {
      final line = AppPalette.light.line;
      await openShell(tester, tall());
      final title = tester.getRect(find.text('T'));
      final save = tester.getRect(find.text('Save'));
      expect(tester.getRect(panel).height, 720 - 2 * 20);
      expect(lines(tester).above.a, 0);
      expect(lines(tester).below, line);

      await tester.scrollUntilVisible(
        find.text('last'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      expect(lines(tester).above, line);
      expect(tester.getRect(find.text('T')), title);
      expect(tester.getRect(find.text('Save')), save);
    });

    testWidgets('a low window gets a tighter dialog', (tester) async {
      Future<EdgeInsets> spaceIn(Size window) async {
        await openShell(tester, tall(), window: window);
        final box = tester.getRect(panel);
        final title = tester.getRect(find.text('T'));
        final button = tester.getRect(find.byType(FilledButton));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        return EdgeInsets.fromLTRB(
          title.left - box.left,
          title.top - box.top,
          box.right - button.right,
          box.bottom - button.bottom,
        );
      }

      expect(
        await spaceIn(const Size(1180, 720)),
        const EdgeInsets.fromLTRB(30, 28, 30, 28),
      );
      expect(
        await spaceIn(const Size(1180, 640)),
        const EdgeInsets.fromLTRB(30, 22, 30, 22),
      );
    });

    testWidgets('a list gets the height that is left', (tester) async {
      Widget list() => AppDialogShell(
        title: 'T',
        compact: false,
        scrollsContent: false,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 46),
            Flexible(
              child: SizedBox(
                key: const Key('list'),
                height: 400,
                child: ListView(children: const [SizedBox(height: 2000)]),
              ),
            ),
          ],
        ),
      );
      final box = find.byKey(const Key('list'));

      await openShell(tester, list());
      expect(tester.getSize(box).height, 400);
      expect(tester.getSize(panel).width, 640);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await openShell(tester, list(), window: const Size(800, 480));
      expect(tester.getSize(box).height, inExclusiveRange(200, 400));
      expect(tester.getSize(panel).height, 480 - 2 * 14);
    });

    testWidgets('the words of a quiet first button are in line', (
      tester,
    ) async {
      await openShell(
        tester,
        AppDialogShell(
          title: 'T',
          content: const Text('body'),
          leadingAction: TextButton(
            onPressed: () {},
            child: const Text('Reset'),
          ),
          actions: [
            FilledButton(onPressed: () {}, child: const Text('Save')),
          ],
        ),
      );

      expect(
        tester.getTopLeft(find.text('Reset')).dx,
        tester.getTopLeft(find.text('body')).dx,
      );
      expect(
        tester.getTopRight(find.byType(FilledButton)).dx,
        tester.getTopRight(panel).dx - 30,
      );
    });

    testWidgets('the first button comes softly and goes at once', (
      tester,
    ) async {
      final canReset = ValueNotifier(false);
      addTearDown(canReset.dispose);
      await openShell(
        tester,
        ValueListenableBuilder(
          valueListenable: canReset,
          builder: (context, value, _) => AppDialogShell(
            title: 'T',
            content: const Text('body'),
            leadingAction: value
                ? TextButton(onPressed: () {}, child: const Text('Reset'))
                : null,
            actions: [
              FilledButton(onPressed: () {}, child: const Text('Save')),
            ],
          ),
        ),
      );
      final save = tester.getRect(find.text('Save'));
      double opacity() => tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.widgetWithText(TextButton, 'Reset'),
                  matching: find.byType(FadeTransition),
                )
                .first,
          )
          .opacity
          .value;

      canReset.value = true;
      await tester.pump();
      expect(opacity(), 0);
      await tester.pump(const Duration(milliseconds: 60));
      expect(opacity(), inExclusiveRange(0, 1));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      expect(tester.getRect(find.text('Save')), save);

      canReset.value = false;
      await tester.pump();
      expect(find.text('Reset'), findsNothing);
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Save')), save);
    });

    testWidgets('buttons that need two rows stay at the end', (tester) async {
      await openShell(
        tester,
        AppDialogShell(
          title: 'T',
          content: const Text('body'),
          leadingAction: OutlinedButton(
            onPressed: () {},
            child: const Text('Something with many words'),
          ),
          actions: [
            OutlinedButton(onPressed: () {}, child: const Text('Cancel')),
            FilledButton(
              onPressed: () {},
              child: const Text('Something else with words'),
            ),
          ],
        ),
      );
      final end = tester.getRect(panel).right - 30;
      final save = tester.getRect(find.byType(FilledButton));

      expect(save.right, end);
      expect(
        save.top,
        tester.getRect(find.byType(OutlinedButton).first).bottom + 8,
      );
    });
  });

  group('questions', () {
    const palette = AppPalette.light;
    bool? result;

    Future<void> ask(
      WidgetTester tester, {
      required bool isDestructive,
    }) async {
      result = null;
      await pumpDialogPage(
        tester,
        hue: (palette) => palette.green,
        onOpen: (context) async {
          result = await showAppConfirmDialog(
            context: context,
            title: 'Sure?',
            message: const Text('body'),
            confirmLabel: 'Yes',
            cancelLabel: 'No',
            isDestructive: isDestructive,
          );
        },
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }

    testWidgets('Enter does not delete anything', (tester) async {
      await ask(tester, isDestructive: true);
      expect(
        veilsOf(tester).single,
        isSameColorAs(AppTheme.veilOf(palette, palette.red)),
      );

      await press(tester, LogicalKeyboardKey.enter);
      expect(find.text('Sure?'), findsNothing);
      expect(result, isFalse);
    });

    testWidgets('one step to the side it does', (tester) async {
      await ask(tester, isDestructive: true);

      await press(tester, LogicalKeyboardKey.tab);
      await press(tester, LogicalKeyboardKey.space);
      expect(result, isTrue);
    });

    testWidgets('Enter agrees when nothing gets lost', (tester) async {
      await ask(tester, isDestructive: false);
      expect(
        veilsOf(tester).single,
        isSameColorAs(AppTheme.veilOf(palette, palette.green)),
      );
      expect(
        AppHueScope.of(tester.element(find.text('Yes'))),
        palette.onRaised(palette.green),
      );

      await press(tester, LogicalKeyboardKey.enter);
      expect(result, isTrue);
    });

    testWidgets('the press that has opened it does not answer it', (
      tester,
    ) async {
      await ask(tester, isDestructive: false);
      await press(tester, LogicalKeyboardKey.escape);
      await press(tester, LogicalKeyboardKey.tab);
      result = null;

      await tester.sendKeyDownEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.enter);
      expect(find.text('Sure?'), findsOneWidget);
      expect(result, isNull);

      await press(tester, LogicalKeyboardKey.enter);
      expect(find.text('Sure?'), findsNothing);
      expect(result, isTrue);
    });

    testWidgets('Escape and a press beside mean no', (tester) async {
      await ask(tester, isDestructive: false);
      await press(tester, LogicalKeyboardKey.escape);
      expect(result, isFalse);

      await ask(tester, isDestructive: false);
      await tester.tapAt(const Offset(20, 300));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });
  });

  for (final (window, menuFontSize) in [
    (const Size(800, 600), 14.0),
    (const Size(980, 600), 20.0),
  ]) {
    for (final locale in AppLocalizations.supportedLocales) {
      testWidgets(
        'fits into ${window.width}×${window.height} '
        'with menu font $menuFontSize in $locale',
        (tester) async {
          final l10n = lookupAppLocalizations(locale);
          final name = TextEditingController();
          addTearDown(name.dispose);
          await openShell(
            tester,
            AppDialogShell(
              title: l10n.addProvider,
              subtitle: l10n.customProviderCompatibilityNote,
              content: Column(
                spacing: 4,
                children: [
                  for (var i = 0; i < 3; i++)
                    AppFieldBox(
                      label: l10n.providerName,
                      controller: name,
                      error: l10n.providerNameRequired,
                    ),
                ],
              ),
              actions: [
                OutlinedButton(onPressed: () {}, child: Text(l10n.cancel)),
                FilledButton(onPressed: () {}, child: Text(l10n.addProvider)),
              ],
            ),
            window: window,
            menuFontSize: menuFontSize,
            locale: locale,
          );

          final box = tester.getRect(panel);
          expect(
            (Offset.zero & window).deflate(14).contains(box.topLeft),
            isTrue,
          );
          expect(box.bottom, lessThanOrEqualTo(window.height - 14));
          expect(find.byType(FilledButton).hitTestable(), findsOneWidget);
          expect(find.byType(OutlinedButton).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
