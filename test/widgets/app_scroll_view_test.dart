import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';

import 'control_harness.dart';

void main() {
  // Widget tests run as Android by default, where the content stops at its end.
  final onMac = TargetPlatformVariant.only(TargetPlatform.macOS);
  const frame = Duration(milliseconds: 16);
  const middle = Offset(590, 360);

  ScrollPosition positionOf(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable)).position;

  /// How far the content is beyond its end, or, with a minus, its top.
  double stretchOf(WidgetTester tester) {
    final position = positionOf(tester);
    return position.pixels -
        position.pixels.clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
  }

  Future<void> scrollToEnd(WidgetTester tester) async {
    positionOf(tester).jumpTo(positionOf(tester).maxScrollExtent);
    await tester.pumpAndSettle();
  }

  /// Shows content that is as high as the returned value says.
  Future<ValueNotifier<double>> pumpContent(WidgetTester tester) async {
    final height = ValueNotifier<double>(2000);
    addTearDown(height.dispose);
    await pumpControl(
      tester,
      AppScrollView(
        child: ValueListenableBuilder(
          valueListenable: height,
          builder: (context, height, _) =>
              SizedBox(width: double.infinity, height: height),
        ),
      ),
    );
    return height;
  }

  /// Pulls with two fingers on the trackpad, down or [up], and leaves them
  /// there. Returns the stretch in every frame.
  Future<List<double>> pull(
    WidgetTester tester,
    TestPointer fingers, {
    required bool up,
    Offset at = middle,
  }) async {
    final stretches = <double>[];
    await tester.sendEventToBinding(fingers.panZoomStart(at));
    for (final (i, y) in [6.0, 24.0, 54.0, 84.0].indexed) {
      await tester.sendEventToBinding(
        fingers.panZoomUpdate(
          at,
          pan: Offset(0, up ? -y : y),
          timeStamp: frame * i,
        ),
      );
      await tester.pump(frame);
      stretches.add(stretchOf(tester).abs());
    }
    return stretches;
  }

  /// Lifts the fingers and returns the stretch in every frame of the bounce.
  Future<List<double>> letGo(WidgetTester tester, TestPointer fingers) async {
    final stretches = <double>[];
    await tester.sendEventToBinding(
      fingers.panZoomEnd(timeStamp: frame * 4),
    );
    for (var i = 0; i < 60; i++) {
      await tester.pump(frame);
      stretches.add(stretchOf(tester).abs());
    }
    await tester.pumpAndSettle();
    expect(stretchOf(tester), 0);
    return stretches;
  }

  void expectSmooth(List<double> stretches) {
    expect(stretches.reduce((a, b) => a > b ? a : b), greaterThan(25));
    for (var i = 1; i < stretches.length; i++) {
      final back = stretches[i - 1] - stretches[i];
      expect(back, lessThan(10), reason: 'frame $i');
    }
  }

  for (final (edge, isEnd) in [('end', true), ('top', false)]) {
    testWidgets('a bounce at the $edge goes on when the view is laid out', (
      tester,
    ) async {
      final height = await pumpContent(tester);
      if (isEnd) await scrollToEnd(tester);
      final fingers = TestPointer(9, PointerDeviceKind.trackpad);

      final pulled = await pull(tester, fingers, up: isEnd);
      height.value += 0.001;
      await tester.pump(frame);
      final held = stretchOf(tester).abs();
      final bounce = await letGo(tester, fingers);

      expectSmooth([...pulled, held, ...bounce]);
    }, variant: onMac);
  }

  testWidgets('a link that leaves the pointer does not stop a bounce', (
    tester,
  ) async {
    await pumpControl(
      tester,
      AppSettingsPage(
        title: 'About',
        children: [
          for (var i = 0; i < 20; i++)
            AppSettingsRow(title: 'Link $i', onTap: () {}),
        ],
      ),
    );
    await scrollToEnd(tester);
    final link = tester.getCenter(find.text('Link 19'));
    final mouse = await addMouse(tester);
    await mouse.moveTo(link);
    await tester.pumpAndSettle();
    final fingers = TestPointer(9, PointerDeviceKind.trackpad);

    expectSmooth([
      ...await pull(tester, fingers, up: true, at: link),
      ...await letGo(tester, fingers),
    ]);
  }, variant: onMac);

  testWidgets('content that gets shorter is at its new end at once', (
    tester,
  ) async {
    final height = await pumpContent(tester);
    await scrollToEnd(tester);

    height.value = 1000;
    await tester.pump();

    final position = positionOf(tester);
    expect(position.pixels, height.value - position.viewportDimension);
  }, variant: onMac);

  testWidgets('content that gets shorter while it is pulled keeps only its '
      'distance from the end', (tester) async {
    // The last one is shorter than the view.
    for (final shorter in [1600.0, 300.0]) {
      final height = await pumpContent(tester);
      await scrollToEnd(tester);
      final fingers = TestPointer(9, PointerDeviceKind.trackpad);
      await pull(tester, fingers, up: true);
      final stretch = stretchOf(tester);
      expect(stretch, greaterThan(20));

      height.value = shorter;
      await tester.pump();

      expect(stretchOf(tester), moreOrLessEquals(stretch, epsilon: 0.01));
      await letGo(tester, fingers);
      await pumpControl(tester, const SizedBox());
    }
  }, variant: onMac);

  testWidgets('content that gets shorter during a bounce does the same', (
    tester,
  ) async {
    final height = await pumpContent(tester);
    await scrollToEnd(tester);
    final fingers = TestPointer(9, PointerDeviceKind.trackpad);
    await pull(tester, fingers, up: true);
    await tester.sendEventToBinding(fingers.panZoomEnd(timeStamp: frame * 4));
    for (var i = 0; i < 6; i++) {
      await tester.pump(frame);
    }
    final stretch = stretchOf(tester);
    expect(stretch, greaterThan(20));

    height.value = 1600;
    await tester.pump(frame);

    expect(stretchOf(tester), moreOrLessEquals(stretch, epsilon: 10));
    await tester.pumpAndSettle();
    expect(stretchOf(tester), 0);
  }, variant: onMac);
}
