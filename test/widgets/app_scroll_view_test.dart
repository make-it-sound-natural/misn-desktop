import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_settings_page.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';

import 'control_harness.dart';

void main() {
  // Only there does the content go beyond its end.
  final onMac = TargetPlatformVariant.only(TargetPlatform.macOS);
  const frame = Duration(milliseconds: 16);

  ScrollPosition positionOf(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable)).position;

  double beyondEnd(WidgetTester tester) =>
      positionOf(tester).pixels - positionOf(tester).maxScrollExtent;

  /// Flicks up with two fingers on the trackpad, from the end of the content,
  /// and returns how far beyond its end the content is in every frame.
  Future<List<double>> flickBeyondEnd(
    WidgetTester tester, {
    required Offset at,
    VoidCallback? onStretched,
  }) async {
    positionOf(tester).jumpTo(positionOf(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    final fingers = TestPointer(9, PointerDeviceKind.trackpad);
    final places = <double>[];
    var time = Duration.zero;
    Future<void> show() async {
      await tester.pump(frame);
      time += frame;
      places.add(beyondEnd(tester));
    }

    await tester.sendEventToBinding(fingers.panZoomStart(at));
    for (final y in [6.0, 24.0, 54.0, 84.0]) {
      await tester.sendEventToBinding(
        fingers.panZoomUpdate(at, pan: Offset(0, -y), timeStamp: time),
      );
      await show();
    }
    onStretched?.call();
    await show();
    await tester.sendEventToBinding(fingers.panZoomEnd(timeStamp: time));
    for (var i = 0; i < 60; i++) {
      await show();
    }
    await tester.pumpAndSettle();
    expect(beyondEnd(tester), 0);
    return places;
  }

  void expectSmooth(List<double> places) {
    expect(places.reduce((a, b) => a > b ? a : b), greaterThan(25));
    for (var i = 1; i < places.length; i++) {
      expect(places[i - 1] - places[i], lessThan(10), reason: 'frame $i');
    }
  }

  testWidgets('a bounce goes on when the content is laid out', (tester) async {
    final words = ValueNotifier('before');
    addTearDown(words.dispose);
    await pumpControl(
      tester,
      AppScrollView(
        child: Column(
          children: [
            const SizedBox(width: double.infinity, height: 900),
            ValueListenableBuilder(
              valueListenable: words,
              builder: (context, words, _) => Text(words),
            ),
          ],
        ),
      ),
    );

    expectSmooth(
      await flickBeyondEnd(
        tester,
        at: const Offset(500, 300),
        onStretched: () => words.value = 'after',
      ),
    );
  }, variant: onMac);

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
    positionOf(tester).jumpTo(positionOf(tester).maxScrollExtent);
    await tester.pumpAndSettle();
    final link = tester.getCenter(find.text('Link 19'));
    final mouse = await addMouse(tester);
    await mouse.moveTo(link);

    expectSmooth(await flickBeyondEnd(tester, at: link));
  }, variant: onMac);

  testWidgets('shorter content is at its new end at once', (tester) async {
    final height = ValueNotifier<double>(2000);
    addTearDown(height.dispose);
    await pumpControl(
      tester,
      AppScrollView(
        child: ValueListenableBuilder(
          valueListenable: height,
          builder: (context, height, _) => SizedBox(height: height, width: 9),
        ),
      ),
    );
    positionOf(tester).jumpTo(positionOf(tester).maxScrollExtent);
    await tester.pump();

    height.value = 1000;
    await tester.pump();

    expect(positionOf(tester).pixels, 1000 - 720);
    expect(beyondEnd(tester), 0);
  }, variant: onMac);
}
