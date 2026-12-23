import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/home/run_button.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';
import 'package:make_it_sound_natural/widgets/app_instant_look.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

import 'home_test_support.dart';

void main() {
  final button = find.byKey(const Key('rewrite-process'));

  Future<List<String>> pumpButton(
    WidgetTester tester, {
    bool isRunning = false,
    bool isEnabled = true,
  }) async {
    final presses = <String>[];
    await pumpInApp(
      tester,
      Scaffold(
        body: Center(
          child: RunButton(
            isRunning: isRunning,
            onPressed: isEnabled ? () => presses.add('press') : null,
          ),
        ),
      ),
    );
    return presses;
  }

  AppMarkPose poseOf(WidgetTester tester) =>
      tester.widget<AppMark>(find.byType(AppMark)).pose;

  double waveOpacityOf(WidgetTester tester) =>
      tester.widget<AppMark>(find.byType(AppMark)).colors.wave.a;

  Future<TestGesture> hover(WidgetTester tester, Offset at) async {
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(at);
    await tester.pump();
    return mouse;
  }

  testWidgets('says what it does and which keys do the same', (tester) async {
    final presses = await pumpButton(tester);

    expect(find.text('Process'), findsOneWidget);
    expect(find.text('⌘'), findsOneWidget);
    expect(find.text('↵'), findsOneWidget);
    expect(poseOf(tester), AppMarkPose.rest);
    await tester.tap(button);
    expect(presses, hasLength(1));
  });

  testWidgets('has a new theme at once', (tester) async {
    Future<void> pump(ThemeMode mode) => tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(menuFontSize: 14),
        darkTheme: AppTheme.dark(menuFontSize: 14),
        themeMode: mode,
        themeAnimationStyle: AnimationStyle.noAnimation,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        builder: (context, app) => AppInstantLook(child: app!),
        home: Scaffold(body: RunButton(isRunning: false, onPressed: () {})),
      ),
    );
    await pump(ThemeMode.light);
    await tester.pumpAndSettle();

    await pump(ThemeMode.dark);

    final inRing = AppPalette.of(tester.element(find.byType(AppMark)));
    expect(inRing, same(AppPalette.dark));
  });

  testWidgets('comes to rest under a pointer that lies still', (tester) async {
    await pumpButton(tester);
    final ring = tester.getCenter(find.byType(AppMark));

    final mouse = await hover(tester, ring);
    await tester.pump(const Duration(seconds: 9));
    expect(poseOf(tester), AppMarkPose.hover);

    // Fails if the ring asks for frames for ever.
    await tester.pumpAndSettle();
    expect(poseOf(tester), AppMarkPose.rest);

    await mouse.moveTo(ring + const Offset(2, 0));
    await tester.pump();
    expect(poseOf(tester), AppMarkPose.hover);
  });

  testWidgets('is off without a text', (tester) async {
    await pumpButton(tester, isEnabled: false);

    expect(poseOf(tester), AppMarkPose.off);
    expect(tester.widget<FilledButton>(button).enabled, isFalse);
  });

  testWidgets('says during a run how to stop it', (tester) async {
    await pumpButton(tester, isRunning: true);

    expect(poseOf(tester), AppMarkPose.running);
    expect(find.text('Processing…'), findsOneWidget);
    expect(find.text('Esc'), findsOneWidget);
    expect(find.text('cancel'), findsOneWidget);
  });

  testWidgets('keeps the ring in the middle of the window', (tester) async {
    for (final isRunning in [false, true]) {
      await pumpButton(tester, isRunning: isRunning);
      final ring = tester.getCenter(find.byType(AppMark));
      expect(ring.dx, moreOrLessEquals(1180 / 2, epsilon: 0.5));
    }
  });

  testWidgets('shows a stop sign a moment after the pointer', (tester) async {
    await pumpButton(tester, isRunning: true);
    await hover(tester, tester.getCenter(find.byType(AppMark)));

    await tester.pump(const Duration(milliseconds: 250));
    expect(waveOpacityOf(tester), 1);
    await tester.pump(const Duration(milliseconds: 200));
    expect(waveOpacityOf(tester), 0);
  });

  testWidgets('shows no stop sign to a pointer that only passes', (
    tester,
  ) async {
    await pumpButton(tester, isRunning: true);
    final mouse = await hover(tester, tester.getCenter(find.byType(AppMark)));
    await tester.pump(const Duration(milliseconds: 250));

    await mouse.moveTo(Offset.zero);
    for (var i = 0; i < 12; i++) {
      expect(waveOpacityOf(tester), 1);
      await tester.pump(const Duration(milliseconds: 16));
    }
  });

  testWidgets('does not take clicks beside the ring', (tester) async {
    final presses = await pumpButton(tester);
    final ring = tester.getRect(find.byType(AppMark));

    // The fields and the cards reach into these corners.
    await tester.tapAt(ring.topLeft + const Offset(4, 4));
    await tester.tapAt(ring.bottomRight - const Offset(4, 4));
    expect(presses, isEmpty);
    await tester.tapAt(ring.centerLeft - const Offset(40, 0));
    expect(presses, hasLength(1));
  });

  testWidgets('Enter and Space press it', (tester) async {
    final presses = await pumpButton(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();

    expect(presses, hasLength(2));
  });

  testWidgets('hides the keys while a message stands there', (tester) async {
    await pumpButton(tester);
    AnimatedOpacity keys() => tester.widget(
      find.ancestor(of: find.text('⌘'), matching: find.byType(AnimatedOpacity)),
    );
    expect(keys().opacity, 1);

    showAppToast(tester.element(button), 'Copied');
    await tester.pump();
    expect(keys().opacity, 0);

    dismissAppToast();
    await tester.pumpAndSettle();
    expect(keys().opacity, 1);
  });
}
