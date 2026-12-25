import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';

import 'control_harness.dart';

void main() {
  const window = Size(400, 300);

  /// A page of ten rows below a fold of 120 px, scrolled by [scrolled].
  Future<ValueNotifier<bool>> pumpPage(
    WidgetTester tester, {
    required bool isOpen,
    required double scrolled,
    bool reducesMotion = false,
  }) async {
    final open = ValueNotifier(isOpen);
    addTearDown(open.dispose);
    final controller = AppScrollController(initialScrollOffset: scrolled);
    addTearDown(controller.dispose);
    await pumpControl(
      tester,
      AppScrollView(
        controller: controller,
        child: Column(
          children: [
            ListenableBuilder(
              listenable: open,
              builder: (context, _) => AppFold(
                child: open.value ? const SizedBox(height: 120) : null,
              ),
            ),
            for (var i = 0; i < 10; i++)
              SizedBox(height: 100, child: Text('row $i')),
          ],
        ),
      ),
      window: window,
      alignment: Alignment.topCenter,
      reducesMotion: reducesMotion,
    );
    return open;
  }

  double topOf(WidgetTester tester, String row) =>
      tester.getTopLeft(find.text(row)).dy;

  /// Where [row] stands in every frame until nothing moves any more.
  Future<Set<double>> placesOf(WidgetTester tester, String row) async {
    final places = <double>{};
    do {
      await tester.pump(const Duration(milliseconds: 16));
      places.add(topOf(tester, row));
    } while (tester.binding.hasScheduledFrame);
    return places;
  }

  testWidgets('closes above the view without moving anything in it', (
    tester,
  ) async {
    final open = await pumpPage(tester, isOpen: true, scrolled: 400);
    final before = topOf(tester, 'row 4');

    open.value = false;

    expect(await placesOf(tester, 'row 4'), {before});
  });

  testWidgets('opens above the view without moving anything in it', (
    tester,
  ) async {
    final open = await pumpPage(tester, isOpen: false, scrolled: 400);
    final before = topOf(tester, 'row 5');

    open.value = true;

    expect(await placesOf(tester, 'row 5'), {before});
    await tester.drag(find.text('row 5'), const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(topOf(tester, 'row 0'), 120, reason: 'the page is longer');
  });

  testWidgets('does the same when macOS asks for less motion', (tester) async {
    final open = await pumpPage(
      tester,
      isOpen: true,
      scrolled: 400,
      reducesMotion: true,
    );
    final before = topOf(tester, 'row 4');

    open.value = false;

    expect(await placesOf(tester, 'row 4'), {before});
  });

  testWidgets('moves what stands below it when it is in view', (tester) async {
    final open = await pumpPage(tester, isOpen: true, scrolled: 0);
    expect(topOf(tester, 'row 0'), 120);

    open.value = false;
    final places = await placesOf(tester, 'row 0');

    expect(places.length, greaterThan(3), reason: 'it moves smoothly');
    expect(topOf(tester, 'row 0'), 0);
  });

  testWidgets('does not scroll over the ends of the page', (tester) async {
    for (final reducesMotion in [false, true]) {
      // It is partly in view, so there is not enough above to scroll.
      final open = await pumpPage(
        tester,
        isOpen: true,
        scrolled: 60,
        reducesMotion: reducesMotion,
      );
      expect(topOf(tester, 'row 0'), 60);

      open.value = false;
      await tester.pumpAndSettle();
      expect(topOf(tester, 'row 0'), 0);

      await pumpControl(tester, const SizedBox());
    }
  });

  testWidgets('keeps the end of the page in view', (tester) async {
    final open = await pumpPage(tester, isOpen: true, scrolled: 820);
    expect(topOf(tester, 'row 9'), 200);

    open.value = false;

    expect(await placesOf(tester, 'row 9'), {200});
  });

  testWidgets(
    'keeps the end in view while one opens and another one closes',
    (
      tester,
    ) async {
      for (final reducesMotion in [false, true]) {
        final isSwapped = ValueNotifier(false);
        final controller = AppScrollController(initialScrollOffset: 820);
        await pumpControl(
          tester,
          AppScrollView(
            controller: controller,
            child: ListenableBuilder(
              listenable: isSwapped,
              builder: (context, _) => Column(
                children: [
                  AppFold(
                    child: isSwapped.value ? const SizedBox(height: 60) : null,
                  ),
                  AppFold(
                    child: isSwapped.value ? null : const SizedBox(height: 120),
                  ),
                  for (var i = 0; i < 10; i++)
                    SizedBox(height: 100, child: Text('row $i')),
                ],
              ),
            ),
          ),
          window: window,
          alignment: Alignment.topCenter,
          reducesMotion: reducesMotion,
        );
        expect(topOf(tester, 'row 9'), 200);

        isSwapped.value = true;

        expect(await placesOf(tester, 'row 9'), {200});
        await pumpControl(tester, const SizedBox());
        isSwapped.dispose();
        controller.dispose();
      }
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );

  testWidgets('works on a page that does not scroll', (tester) async {
    Widget fold({required bool isOpen}) => AppFold(
      child: isOpen ? const SizedBox(width: 50, height: 50) : null,
    );
    await pumpControl(tester, fold(isOpen: true));

    await pumpControl(tester, fold(isOpen: false));
    await tester.pumpAndSettle();

    expect(tester.getSize(find.byType(AppFold)).height, 0);
  });
}
