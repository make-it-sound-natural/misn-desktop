import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';

const _words = 'A few words that need more than one line in this narrow place';

void main() {
  final below = find.byKey(const Key('below'));

  Future<void> pumpFold(
    WidgetTester tester,
    Widget? child, {
    bool reducesMotion = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reducesMotion),
        child: Material(
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 200,
              child: Column(
                children: [
                  AppFold(child: child),
                  TextButton(
                    key: const Key('below'),
                    onPressed: () {},
                    child: const Text('below'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  double room(WidgetTester tester) => tester.getTopLeft(below).dy;

  /// How much room the child has in every frame until it rests.
  Future<List<double>> roomOverTime(WidgetTester tester) async {
    final rooms = [room(tester)];
    for (var time = 0; time < 200; time += 20) {
      await tester.pump(const Duration(milliseconds: 20));
      rooms.add(room(tester));
    }
    return rooms;
  }

  /// No step is larger than a third of the whole way.
  void expectSmooth(List<double> rooms) {
    final way = (rooms.last - rooms.first).abs();
    for (var i = 1; i < rooms.length; i++) {
      expect((rooms[i] - rooms[i - 1]).abs(), lessThan(way / 3));
    }
  }

  testWidgets('what is there from the start just stands there', (
    tester,
  ) async {
    await pumpFold(tester, const Text(_words));

    expect(room(tester), tester.getSize(find.text(_words)).height);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('what comes gets its room without a jump', (tester) async {
    await pumpFold(tester, null);
    expect(room(tester), 0);

    await pumpFold(tester, const Text(_words));
    final size = tester.getSize(find.text(_words));
    final rooms = await roomOverTime(tester);
    expect(rooms.first, 0);
    expect(rooms.last, size.height);
    expect(rooms, orderedEquals([...rooms]..sort()));
    expectSmooth(rooms);
    expect(tester.getSize(find.text(_words)), size);

    await tester.pump(const Duration(milliseconds: 1));
    expect(room(tester), size.height);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('its words stay as they are, only their room changes', (
    tester,
  ) async {
    await pumpFold(tester, null);
    await pumpFold(tester, const Text(_words));
    await tester.pump();
    final size = tester.getSize(find.text(_words));
    for (var time = 0; time < 200; time += 20) {
      expect(tester.getSize(find.text(_words)), size);
      expect(tester.getTopLeft(find.text(_words)), Offset.zero);
      expect(find.byType(AppFold), paints..clipRect());
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.byType(AppFold), isNot(paints..clipRect()));
  });

  testWidgets('what goes cannot be used any more', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await pumpFold(
      tester,
      TextButton(onPressed: () => taps++, child: const Text('undo')),
    );
    final full = room(tester);

    await pumpFold(tester, null);
    expect(room(tester), full);
    expect(find.semantics.byLabel('undo'), findsNothing);
    await tester.tap(find.text('undo'), warnIfMissed: false);
    expect(taps, 0);

    final rooms = await roomOverTime(tester);
    expect(rooms.first, full);
    expect(rooms.last, 0);
    expectSmooth(rooms);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pump();
    expect(find.text('undo'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
    semantics.dispose();
  });

  testWidgets('it can turn round on its way', (tester) async {
    await pumpFold(tester, const Text(_words));
    final full = room(tester);
    await pumpFold(tester, null);
    await tester.pump(const Duration(milliseconds: 60));
    final half = room(tester);
    expect(half, inExclusiveRange(0, full));

    await pumpFold(tester, const Text(_words));
    expect(room(tester), half);
    await tester.pump(const Duration(milliseconds: 10));
    expect(room(tester), greaterThanOrEqualTo(half));
    await tester.pumpAndSettle();
    expect(room(tester), full);
  });

  for (final reducesMotion in [false, true]) {
    final motion = reducesMotion ? 'without' : 'with';

    testWidgets('the focus goes to the nearest control $motion motion', (
      tester,
    ) async {
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await pumpFold(
        tester,
        TextButton(
          focusNode: focus,
          onPressed: () {},
          child: const Text('undo'),
        ),
        reducesMotion: reducesMotion,
      );
      focus.requestFocus();
      await tester.pump();

      await pumpFold(tester, null, reducesMotion: reducesMotion);
      await tester.pumpAndSettle();
      expect(find.text('undo'), findsNothing);
      expect(
        Focus.of(tester.element(find.text('below'))).hasPrimaryFocus,
        isTrue,
      );
    });
  }

  testWidgets('it is where it belongs at once with less motion', (
    tester,
  ) async {
    await pumpFold(tester, null, reducesMotion: true);
    await pumpFold(tester, const Text(_words), reducesMotion: true);
    expect(room(tester), tester.getSize(find.text(_words)).height);

    await pumpFold(tester, null, reducesMotion: true);
    expect(room(tester), 0);
  });

  testWidgets('a place where nothing ever stood can go', (tester) async {
    await pumpFold(tester, null);
    await tester.pumpWidget(const SizedBox());

    expect(tester.takeException(), isNull);
  });
}
