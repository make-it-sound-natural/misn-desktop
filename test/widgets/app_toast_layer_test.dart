import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/app_toast_layout.dart';

/// Where a message stands, how it comes and goes, and how long it stays.
void main() {
  const window = Size(1000, 600);
  const buttonKey = Key('button');
  const pageKey = Key('page');
  final navigator = GlobalKey<NavigatorState>();
  final theme = AppTheme.light(menuFontSize: 14);

  /// A screen with the main button at [center].
  Widget mainScreen({
    Offset center = const Offset(500, 300),
    ({double above, double below})? room,
  }) => Scaffold(
    body: Stack(
      children: [
        Positioned(
          left: center.dx - 38,
          top: center.dy - 38,
          child: AppToastTarget(
            placement: AppToastPlacement.beside,
            room: room,
            child: const SizedBox(key: buttonKey, width: 76, height: 76),
          ),
        ),
      ],
    ),
  );

  /// A screen with a page beside its list of sections.
  const settings = Scaffold(
    body: Row(
      children: [
        SizedBox(width: 248),
        Expanded(
          child: AppToastTarget(
            placement: AppToastPlacement.below,
            child: SizedBox.expand(key: pageKey),
          ),
        ),
      ],
    ),
  );

  Future<BuildContext> pumpApp(
    WidgetTester tester,
    Widget home, {
    bool isCalm = false,
    TextDirection textDirection = TextDirection.ltr,
  }) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = window;
    addTearDown(tester.view.reset);
    if (isCalm) {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: theme,
        home: home,
        builder: (context, child) =>
            Directionality(textDirection: textDirection, child: child!),
      ),
    );
    return tester.element(find.byType(Scaffold));
  }

  Finder toast([String? text]) => text == null
      ? find.byType(AppToast)
      : find.widgetWithText(AppToast, text);

  group('stands', () {
    testWidgets('beside the main button', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pumpAndSettle();

      final message = tester.getRect(toast());
      expect(message.left, 554);
      expect(message.center.dy, 300);
    });

    testWidgets('on the other side from right to left', (tester) async {
      final context = await pumpApp(
        tester,
        mainScreen(),
        textDirection: TextDirection.rtl,
      );
      showAppToast(context, 'Applied');
      await tester.pumpAndSettle();

      expect(tester.getRect(toast()).right, 446);
      expect(tester.getRect(toast()).center.dy, 300);
    });

    testWidgets('lower than the button when it is too high for the room above '
        'it', (tester) async {
      final context = await pumpApp(
        tester,
        mainScreen(room: (above: 24, below: 46)),
      );
      Future<Rect> show(int words) async {
        showAppToast(context, 'word ' * words, kind: AppToastKind.error);
        await tester.pumpAndSettle();
        return tester.getRect(toast()).inflate(AppToastLayout.rim);
      }

      expect((await show(3)).center.dy, 300);
      expect((await show(14)).top, 300 - 24);
      // It fills the room before it covers anything, and one that is too high
      // for all of it stands in the middle again.
      expect((await show(36)).bottom, 300 + 46);
      expect((await show(60)).center.dy, 300);
    });

    testWidgets('over the lower edge of a page', (tester) async {
      final context = await pumpApp(tester, settings);
      showAppToast(context, 'Saved');
      await tester.pumpAndSettle();

      final page = tester.getRect(find.byKey(pageKey));
      expect(tester.getRect(toast()).center.dx, page.center.dx);
      expect(tester.getRect(toast()).bottom, page.bottom - 24);
    });

    testWidgets('at the bottom of the window without a target', (tester) async {
      final context = await pumpApp(tester, const Scaffold());
      showAppToast(context, 'Saved');
      await tester.pumpAndSettle();

      expect(tester.getRect(toast()).center.dx, window.width / 2);
      expect(tester.getRect(toast()).bottom, window.height - 24);
    });

    testWidgets('inside the window, however long it is', (tester) async {
      final screens = {
        mainScreen(): 54 + 500.0,
        mainScreen(center: const Offset(700, 60)): 54 + 700.0,
        settings: 248 + 20.0,
        const Scaffold(): 20.0,
      };
      for (final MapEntry(key: screen, value: start) in screens.entries) {
        final context = await pumpApp(tester, screen);
        for (final length in [40, 200, 6000]) {
          showAppToast(context, 'word ' * length, kind: AppToastKind.error);
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final message = tester.getRect(toast());
          expect(message.left, greaterThanOrEqualTo(start));
          expect(message.right, lessThanOrEqualTo(window.width - 20));
          expect(message.top, greaterThanOrEqualTo(0));
          expect(message.bottom, lessThanOrEqualTo(window.height));
        }
      }
    });

    testWidgets('at its target when that moves or the window changes', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pumpAndSettle();

      await pumpApp(tester, mainScreen(center: const Offset(520, 200)));
      expect(tester.getRect(toast()).left, 574);
      expect(tester.getRect(toast()).center.dy, 200);

      await pumpApp(tester, settings);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(800, 500);
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).bottom, 476);
      expect(tester.getRect(toast()).center.dx, 524);
    });
  });

  group('stays', () {
    testWidgets('as long as what it says needs', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      const seconds = {
        AppToastKind.success: 2,
        AppToastKind.neutral: 4,
        AppToastKind.warning: 4,
        AppToastKind.error: 120,
      };
      for (final MapEntry(key: kind, value: time) in seconds.entries) {
        showAppToast(context, kind.name, kind: kind);
        await tester.pump();
        await tester.pump(Duration(milliseconds: time * 1000 - 500));
        expect(appToastMessage.value, kind.name);

        await tester.pump(const Duration(milliseconds: 500));
        expect(appToastMessage.value, isNull, reason: '${kind.name} is over');
        await tester.pumpAndSettle();
        expect(toast(), findsNothing);
      }
    });

    testWidgets('as long as the caller wants', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(
        context,
        'Could not refresh',
        kind: AppToastKind.error,
        duration: const Duration(seconds: 8),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 7500));
      expect(toast(), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(toast(), findsNothing);
    });

    testWidgets('until the next one comes, which has all of its own time', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'First');
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));

      showAppToast(context, 'Second');
      await tester.pump();
      expect(toast('First'), findsNothing);
      expect(toast('Second'), findsOneWidget);

      await tester.pump(const Duration(seconds: 3));
      expect(toast('Second'), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(toast(), findsNothing);
    });

    testWidgets('until it is closed', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(toast(), findsNothing);

      dismissAppToast();
      expect(tester.takeException(), isNull);
    });

    testWidgets('until what it is about is settled', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Failed', subject: 'access');
      await tester.pumpAndSettle();

      dismissAppToast(subject: 'speed');
      expect(appToastMessage.value, 'Failed');
      dismissAppToast(subject: 'access');
      expect(appToastMessage.value, isNull);

      showAppToast(context, 'Something else');
      await tester.pumpAndSettle();
      dismissAppToast(subject: 'access');
      expect(appToastMessage.value, 'Something else');
      dismissAppToast();
      await tester.pumpAndSettle();
    });

    testWidgets('no longer than its window, and leaves no timer', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();
      expect(appToastMessage.value, 'Failed');

      await tester.pumpWidget(const SizedBox());
      expect(appToastMessage.value, isNull);

      final next = await pumpApp(tester, mainScreen(), isCalm: true);
      expect(toast(), findsNothing);
      showAppToast(next, 'Next');
      await tester.pumpAndSettle();
      expect(toast('Next'), findsOneWidget);
    });
  });

  group('when another screen opens', () {
    Future<void> open(WidgetTester tester, Widget screen) async {
      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (context) => screen),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('it moves to the target there and back', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).left, 554);

      await open(tester, settings);
      expect(toast('Failed'), findsOneWidget);
      expect(tester.getRect(toast()).bottom, window.height - 24);
      expect(tester.getRect(toast()).center.dx, 624);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).left, 554);
      expect(tester.getRect(toast()).center.dy, 300);
    });

    testWidgets('it is never gone in between, and its time goes on', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));

      unawaited(
        navigator.currentState!.push(
          MaterialPageRoute<void>(builder: (context) => settings),
        ),
      );
      for (var ms = 0; ms < 1000; ms += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(toast(), findsOneWidget, reason: 'after $ms ms');
        expect(tester.takeException(), isNull);
      }
      expect(appToastMessage.value, 'Applied');

      await tester.pump(const Duration(seconds: 1));
      expect(appToastMessage.value, isNull);
      await tester.pumpAndSettle();
    });

    testWidgets('it waits for a screen that slides in', (tester) async {
      final context = await pumpApp(tester, settings);
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();

      unawaited(
        navigator.currentState!.push(
          PageRouteBuilder<void>(
            pageBuilder: (context, _, _) => mainScreen(),
            transitionsBuilder: (context, shown, _, child) => SlideTransition(
              position: shown.drive(
                Tween(begin: const Offset(1, 0), end: Offset.zero),
              ),
              child: child,
            ),
          ),
        ),
      );
      for (var ms = 0; ms < 600; ms += 20) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(tester.takeException(), isNull, reason: 'after $ms ms');
      }
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).left, 554);
    });

    testWidgets('it goes to the bottom where there is no target', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();

      await open(tester, const Scaffold());
      expect(tester.getRect(toast()).center.dx, window.width / 2);
      expect(tester.getRect(toast()).bottom, window.height - 24);
    });

    testWidgets('it does not wait there when it was about to leave', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pumpAndSettle();

      dismissAppToast();
      unawaited(
        navigator.currentState!.push(
          PageRouteBuilder<void>(
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
            pageBuilder: (context, _, _) => settings,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(AppToast, skipOffstage: false), findsNothing);
    });

    testWidgets('its focused button does not keep the focus of a screen that '
        'has gone', (tester) async {
      await pumpApp(tester, mainScreen());
      await open(tester, settings);
      showAppToast(
        tester.element(find.byKey(pageKey)),
        'Failed',
        kind: AppToastKind.error,
      );
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      navigator.currentState!.pop();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(tester.getRect(toast()).left, 554);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(toast(), findsNothing);
    });
  });

  group('a dialog', () {
    /// The button of a message, if the pointer can reach it.
    Finder close() => find.byTooltip('Close').hitTestable();

    Future<void> open(WidgetTester tester) async {
      unawaited(
        showDialog<void>(
          context: navigator.currentContext!,
          builder: (context) => const Dialog(child: Text('Question')),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('that opens later covers the message, which keeps its place', (
      tester,
    ) async {
      for (final screen in [mainScreen(), settings]) {
        final context = await pumpApp(tester, screen);
        showAppToast(context, 'Failed', kind: AppToastKind.error);
        await tester.pumpAndSettle();
        final place = tester.getRect(toast());
        expect(close(), findsOneWidget);
        expect(find.semantics.byLabel('Failed'), findsOne);

        await open(tester);
        expect(tester.getRect(toast()), place);
        expect(close(), findsNothing);
        expect(find.semantics.byLabel('Failed'), findsNothing);

        navigator.currentState!.pop();
        await tester.pumpAndSettle();
        expect(tester.getRect(toast()), place);
        await tester.tap(close());
        await tester.pumpAndSettle();
        expect(toast(), findsNothing);
      }
    });

    testWidgets('lies below a message that comes later on a page', (
      tester,
    ) async {
      final context = await pumpApp(tester, settings);
      await open(tester);
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();
      final place = tester.getRect(toast());
      expect(place.bottom, window.height - 24);
      expect(place.center.dx, 624);
      expect(close(), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()), place);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(toast(), findsNothing);
    });

    testWidgets('covers what comes later beside the button, but not its own '
        'messages', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      await open(tester);
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).left, 554);
      expect(close(), findsNothing);

      showAppToast(
        tester.element(find.text('Question')),
        'The name is taken',
        kind: AppToastKind.error,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).left, 554);
      expect(close(), findsOneWidget);
    });
  });

  group('its movement', () {
    double opacityOf(WidgetTester tester) => tester
        .widget<Opacity>(
          find.ancestor(of: toast(), matching: find.byType(Opacity)).first,
        )
        .opacity;

    testWidgets('comes from the button', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pump();
      expect(opacityOf(tester), 0);
      expect(tester.getRect(toast()).left, 534);

      await tester.pump(const Duration(milliseconds: 60));
      expect(opacityOf(tester), inExclusiveRange(0, 1));
      expect(tester.getRect(toast()).left, inExclusiveRange(534, 554));

      await tester.pump(const Duration(milliseconds: 160));
      expect(opacityOf(tester), 1);
      expect(tester.getRect(toast()).left, 554);
    });

    testWidgets('comes from below on a page', (tester) async {
      final context = await pumpApp(tester, settings);
      showAppToast(context, 'Saved');
      await tester.pump();

      expect(tester.getRect(toast()).bottom, window.height - 24 + 16);
      await tester.pumpAndSettle();
      expect(tester.getRect(toast()).bottom, window.height - 24);
    });

    testWidgets('fades away where it stands', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pumpAndSettle();
      final place = tester.getRect(toast());

      dismissAppToast();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      final fade = tester.widget<FadeTransition>(
        find.ancestor(of: toast(), matching: find.byType(FadeTransition)).first,
      );
      expect(fade.opacity.value, inExclusiveRange(0, 1));
      expect(tester.getRect(toast()), place);

      await tester.pumpAndSettle();
      expect(toast(), findsNothing);
    });

    testWidgets('is left out when macOS asks for less motion', (tester) async {
      final context = await pumpApp(tester, mainScreen(), isCalm: true);
      showAppToast(context, 'Applied');
      await tester.pump();
      expect(opacityOf(tester), 1);
      expect(tester.getRect(toast()).left, 554);

      dismissAppToast();
      await tester.pump();
      await tester.pump();
      expect(toast(), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('goes when macOS asks for less motion while it fades', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final context = await pumpApp(tester, mainScreen());
    showAppToast(context, 'Applied');
    await tester.pumpAndSettle();

    dismissAppToast();
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(toast(), findsNothing);
  });

  group('the screen below', () {
    testWidgets('takes the clicks beside the message', (tester) async {
      final clicks = <Offset>[];
      final context = await pumpApp(
        tester,
        Scaffold(
          body: AppToastTarget(
            placement: AppToastPlacement.below,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => clicks.add(details.globalPosition),
              child: const SizedBox.expand(),
            ),
          ),
        ),
      );
      showAppToast(context, 'Saved');
      await tester.pumpAndSettle();
      final message = tester.getRect(toast());

      await tester.tapAt(message.center);
      expect(clicks, isEmpty);
      for (final place in [
        message.centerLeft - const Offset(12, 0),
        message.centerRight + const Offset(12, 0),
        message.topCenter - const Offset(0, 12),
        message.bottomCenter + const Offset(0, 12),
      ]) {
        await tester.tapAt(place);
      }
      expect(clicks, hasLength(4));
    });

    testWidgets('takes the clicks at once when the message leaves', (
      tester,
    ) async {
      var clicks = 0;
      final context = await pumpApp(
        tester,
        Scaffold(
          body: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => clicks++,
            child: const SizedBox.expand(),
          ),
        ),
      );
      showAppToast(context, 'Saved');
      await tester.pumpAndSettle();
      final message = tester.getRect(toast());

      dismissAppToast();
      await tester.pump();
      await tester.tapAt(message.center);
      expect(clicks, 1);
      await tester.pumpAndSettle();
    });

    testWidgets('puts its menus over the message', (tester) async {
      final menu = MenuController();
      final context = await pumpApp(
        tester,
        Scaffold(
          body: AppToastTarget(
            placement: AppToastPlacement.below,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: MenuAnchor(
                controller: menu,
                menuChildren: [
                  MenuItemButton(
                    onPressed: () {},
                    child: const SizedBox(width: 400, height: 200),
                  ),
                ],
                child: const SizedBox(width: 400, height: 20),
              ),
            ),
          ),
        ),
      );
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();
      menu.open();
      await tester.pumpAndSettle();

      final item = tester.getRect(find.byType(MenuItemButton));
      expect(item.contains(tester.getCenter(toast())), isTrue);
      expect(find.byTooltip('Close').hitTestable(), findsNothing);
    });

    testWidgets('hears which message is there', (tester) async {
      final context = await pumpApp(tester, mainScreen());
      final heard = <String?>[];
      void listen() => heard.add(appToastMessage.value);
      appToastMessage.addListener(listen);
      addTearDown(() => appToastMessage.removeListener(listen));

      showAppToast(context, 'First');
      await tester.pumpAndSettle();
      showAppToast(context, 'Second');
      await tester.pumpAndSettle();
      dismissAppToast();
      await tester.pumpAndSettle();

      expect(heard, ['First', 'Second', null]);
    });
  });

  group('its buttons', () {
    testWidgets('close it before they do their work, and work once', (
      tester,
    ) async {
      final seen = <String?>[];
      final context = await pumpApp(tester, mainScreen());
      showAppToast(
        context,
        'The key was rejected',
        kind: AppToastKind.error,
        action: AppToastAction(
          label: 'Check key',
          onPressed: () => seen.add(appToastMessage.value),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(seen, [null]);

      await tester.pump(const Duration(milliseconds: 20));
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.tap(find.text('Check key'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(seen, [null]);
      expect(toast(), findsNothing);
    });

    testWidgets('are reached with Tab, and give the focus back', (
      tester,
    ) async {
      final field = FocusNode();
      addTearDown(field.dispose);
      final context = await pumpApp(
        tester,
        Scaffold(
          body: AppToastTarget(
            placement: AppToastPlacement.below,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(width: 200, child: TextField(focusNode: field)),
            ),
          ),
        ),
      );
      field.requestFocus();
      showAppToast(context, 'Failed', kind: AppToastKind.error);
      await tester.pumpAndSettle();
      expect(field.hasPrimaryFocus, isTrue, reason: 'a message takes no focus');

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final close = find.descendant(
        of: find.byType(IconButton),
        matching: find.byType(Focus),
      );
      expect(Focus.of(tester.element(close.last)).hasFocus, isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(toast(), findsNothing);
      expect(field.hasPrimaryFocus, isTrue);
    });
  });

  group('while the window is hidden', () {
    void hide(WidgetTester tester) => [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);

    void show(WidgetTester tester) => [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ].forEach(tester.binding.handleAppLifecycleStateChanged);

    testWidgets('its time runs out, and nothing is left to fade', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      showAppToast(context, 'Applied');
      await tester.pumpAndSettle();

      hide(tester);
      await tester.binding.delayed(const Duration(seconds: 5));
      expect(appToastMessage.value, isNull);

      show(tester);
      await tester.pump();
      expect(toast(), findsNothing);
    });

    testWidgets('an old message is not shown any more afterwards', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      hide(tester);
      showAppToast(context, 'Older', duration: Duration.zero);
      showAppToast(context, 'Old', duration: Duration.zero);

      show(tester);
      await tester.pump();
      expect(toast('Older'), findsNothing);
      expect(
        tester
            .widget<Opacity>(
              find.ancestor(of: toast(), matching: find.byType(Opacity)).first,
            )
            .opacity,
        0,
      );
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump();
      expect(toast(), findsNothing);
      expect(appToastMessage.value, isNull);
    });

    testWidgets('a message that has come meanwhile is there afterwards', (
      tester,
    ) async {
      final context = await pumpApp(tester, mainScreen());
      hide(tester);
      showAppToast(context, 'Failed', kind: AppToastKind.error);

      show(tester);
      await tester.pumpAndSettle();
      expect(toast('Failed'), findsOneWidget);
    });
  });
}
