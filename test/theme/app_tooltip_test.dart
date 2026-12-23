import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../widgets/control_harness.dart';

const _words = 'Clear text';

void main() {
  testWidgets('waits until the pointer rests, and goes at once', (
    tester,
  ) async {
    await pumpControl(tester, const _Button());
    final mouse = await addMouse(tester);

    await mouse.moveTo(tester.getCenter(find.byType(_Button)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(_words), findsNothing);
    await tester.pump(const Duration(milliseconds: 40));
    expect(find.text(_words), findsOneWidget);
    await tester.pumpAndSettle();

    await mouse.moveTo(Offset.zero);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text(_words), findsNothing);
  });

  for (final menuFontSize in [14.0, 20.0]) {
    testWidgets('stands close below a round button at $menuFontSize', (
      tester,
    ) async {
      await pumpControl(tester, const _Button(), menuFontSize: menuFontSize);
      await _rest(tester);

      final button = tester.getRect(find.byType(_Button));
      final box = _box(tester);
      expect(box.top, moreOrLessEquals(button.bottom + 6, epsilon: 0.5));
      expect(box.center.dx, moreOrLessEquals(button.center.dx, epsilon: 0.5));
    });
  }

  testWidgets('stays in the middle below a button near the edge', (
    tester,
  ) async {
    await pumpControl(
      tester,
      const Padding(
        padding: EdgeInsets.all(16),
        child: _Button(words: 'Undo'),
      ),
      alignment: Alignment.topRight,
    );
    await _rest(tester);

    expect(
      _box(tester).center.dx,
      moreOrLessEquals(tester.getCenter(find.byType(_Button)).dx, epsilon: 0.5),
    );
  });

  testWidgets('leaves 6 px to the edge of the window', (tester) async {
    await pumpControl(
      tester,
      const Padding(
        padding: EdgeInsets.all(8),
        child: _Button(words: 'Always on top, also over a full screen app'),
      ),
      alignment: Alignment.topRight,
    );
    await _rest(tester);

    expect(_box(tester).right, moreOrLessEquals(1180 - 6, epsilon: 0.5));
  });

  testWidgets('breaks long words into lines', (tester) async {
    await pumpControl(
      tester,
      const _Button(
        words:
            'Makes the pasted text follow the style that you have chosen for '
            'this app, not the one that is chosen for all of them',
      ),
    );
    await _rest(tester);

    expect(_box(tester).width, lessThanOrEqualTo(320));
    expect(_box(tester).height, greaterThan(50));
  });
}

/// Lets a mouse rest on the button until the words are there.
Future<void> _rest(WidgetTester tester) async {
  final mouse = await addMouse(tester);
  await mouse.moveTo(tester.getCenter(find.byType(_Button)));
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
}

/// The box as it looks. A part of it is painted as its shadow.
Rect _box(WidgetTester tester) {
  final box = find
      .ancestor(
        of: find.text(tester.widget<_Button>(find.byType(_Button)).words),
        matching: find.byType(DecoratedBox),
      )
      .first;
  final decoration =
      tester.widget<DecoratedBox>(box).decoration as BoxDecoration;
  return tester.getRect(box).inflate(decoration.boxShadow!.single.spreadRadius);
}

class _Button extends StatelessWidget {
  const _Button({this.words = _words});

  final String words;

  @override
  Widget build(BuildContext context) => IconButton(
    onPressed: () {},
    tooltip: words,
    icon: const SizedBox.square(dimension: 18),
  );
}
