import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_animated_rows.dart';

typedef _Item = ({int id, String name});

const _Item _one = (id: 1, name: 'one');
const _Item _two = (id: 2, name: 'two');
const _Item _three = (id: 3, name: 'three');

void main() {
  const height = 48.0;
  final below = find.byKey(const Key('below'));

  Widget rows(List<_Item> items, {AppRowEntrance? entrance}) =>
      AppAnimatedRows<_Item>(
        items: items,
        idOf: (item) => item.id,
        entrance: entrance ?? AppRowEntrance.slide,
        itemBuilder: (context, item) => SizedBox(
          height: height,
          child: TextButton(
            onPressed: () {},
            child: Text(item.name),
          ),
        ),
      );

  Future<void> pumpRows(
    WidgetTester tester,
    List<_Item> items, {
    bool reducesMotion = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reducesMotion),
        child: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                rows(items),
                const SizedBox(key: Key('below'), height: 1),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  double top(WidgetTester tester, String name) =>
      tester.getTopLeft(find.widgetWithText(TextButton, name)).dy;
  double opacity(WidgetTester tester, String name) => tester
      .widgetList<FadeTransition>(
        find.ancestor(
          of: find.text(name),
          matching: find.descendant(
            of: find.byType(AppAnimatedRows<_Item>),
            matching: find.byType(FadeTransition),
          ),
        ),
      )
      .fold(1, (opacity, fade) => opacity * fade.opacity.value);
  double end(WidgetTester tester) => tester.getTopLeft(below).dy;

  testWidgets('the first rows just stand there', (tester) async {
    await pumpRows(tester, [_one, _two]);

    expect(top(tester, 'two'), height);
    expect(end(tester), 2 * height);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a new row stands at its place while the others make room', (
    tester,
  ) async {
    await pumpRows(tester, [_one, _three]);
    await pumpRows(tester, [_one, _two, _three]);
    expect(top(tester, 'three'), height);

    final list = find.byType(AppAnimatedRows<_Item>);
    var last = height;
    for (var time = 20; time <= 220; time += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(top(tester, 'two'), height);
      expect(list, isNot(paints..clipRect()));
      expect(top(tester, 'three'), greaterThan(last));
      last = top(tester, 'three');
    }
    expect(last, 2 * height);
    await tester.pump(const Duration(milliseconds: 1));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a new row fades in, the others do not', (tester) async {
    await pumpRows(tester, [_one, _three]);
    await pumpRows(tester, [_one, _two, _three]);
    expect(opacity(tester, 'two'), 0);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(opacity(tester, 'two'), inExclusiveRange(0, 1));
    expect(opacity(tester, 'one'), 1);
    expect(opacity(tester, 'three'), 1);

    await tester.pumpAndSettle();
    expect(opacity(tester, 'two'), 1);
  });

  testWidgets('new rows wait until the old ones are gone', (tester) async {
    await pumpRows(tester, [_one, _two]);
    await pumpRows(tester, [_two, _three]);
    expect(find.text('one'), findsOneWidget);
    expect(end(tester), 2 * height);

    await tester.pump(const Duration(milliseconds: 100));
    expect(end(tester), inExclusiveRange(height, 2 * height));
    expect(find.text('three'), findsNothing);

    await tester.pump(const Duration(milliseconds: 101));
    await tester.pump();
    expect(find.text('one'), findsNothing);
    expect(find.text('three'), findsOneWidget);
    expect(top(tester, 'two'), 0);
    expect(end(tester), height);

    await tester.pumpAndSettle();
    expect(end(tester), 2 * height);
  });

  testWidgets('a row that leaves cannot be used, and passes the focus on', (
    tester,
  ) async {
    await pumpRows(tester, [_one, _two, _three]);
    Focus.of(tester.element(find.text('two'))).requestFocus();
    await tester.pump();

    await pumpRows(tester, [_one, _three]);
    await tester.pump();
    expect(find.text('two').hitTestable(), findsNothing);
    await tester.pumpAndSettle();
    expect(
      Focus.of(tester.element(find.text('three'))).hasPrimaryFocus,
      isTrue,
    );
  });

  testWidgets('a row that comes back stands up again', (tester) async {
    await pumpRows(tester, [_one, _two]);
    await pumpRows(tester, [_two]);
    await tester.pump(const Duration(milliseconds: 60));
    final half = end(tester);

    await pumpRows(tester, [_one, _two]);
    expect(end(tester), half);
    await tester.pumpAndSettle();
    expect(end(tester), 2 * height);
    expect(find.text('one'), findsOneWidget);
  });

  testWidgets('a row that changes does so at once', (tester) async {
    await pumpRows(tester, [_one, _two]);
    await pumpRows(tester, [(id: 1, name: 'uno'), _two]);

    expect(find.text('one'), findsNothing);
    expect(find.text('uno'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('it notices a change in the same list', (tester) async {
    final items = [_one, _two];
    await pumpRows(tester, items);
    items.removeAt(0);
    await pumpRows(tester, items);
    expect(end(tester), 2 * height);

    await tester.pumpAndSettle();
    expect(find.text('one'), findsNothing);
    expect(end(tester), height);
  });

  testWidgets('with less motion every change is there at once', (
    tester,
  ) async {
    await pumpRows(tester, [_one, _two], reducesMotion: true);
    await pumpRows(tester, [_two, _three], reducesMotion: true);
    expect(end(tester), height);
    await tester.pump();

    expect(find.text('one'), findsNothing);
    expect(find.text('three'), findsOneWidget);
    expect(end(tester), 2 * height);
  });

  group('something large at the end of a page', () {
    Future<ScrollPosition> pumpPage(
      WidgetTester tester,
      List<_Item> items, {
      bool reducesMotion = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reducesMotion),
            child: Material(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: 700),
                    rows(items, entrance: AppRowEntrance.reveal),
                    const SizedBox(height: 300),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      return tester.state<ScrollableState>(find.byType(Scrollable)).position;
    }

    testWidgets('comes into view with some room below it', (tester) async {
      await pumpPage(tester, [_one]);
      final position = await pumpPage(tester, [_one, _two]);
      expect(position.pixels, 0);
      expect(tester.getSize(find.byType(AppAnimatedRows<_Item>)).height, 96);

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(position.pixels, greaterThan(0));
      expect(opacity(tester, 'two'), inExclusiveRange(0, 1));
      expect(opacity(tester, 'one'), 1);
      await tester.pumpAndSettle();
      expect(
        tester.getBottomLeft(find.widgetWithText(TextButton, 'two')).dy,
        600 - 90,
      );
    });

    testWidgets('is there at once with less motion', (tester) async {
      await pumpPage(tester, [_one], reducesMotion: true);
      await pumpPage(tester, [_one, _two], reducesMotion: true);
      await tester.pump();

      expect(
        tester.getBottomLeft(find.widgetWithText(TextButton, 'two')).dy,
        600 - 90,
      );
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
