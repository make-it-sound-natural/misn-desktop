import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/out_of_reach.dart';

void main() {
  late List<String> pressed;
  setUp(() => pressed = []);

  Future<void> pump(WidgetTester tester, {required bool isOut}) {
    Widget button(String name) =>
        TextButton(onPressed: () => pressed.add(name), child: Text(name));
    return tester.pumpWidget(
      MaterialApp(
        home: Column(
          children: [
            button('first'),
            OutOfReach(isOut: isOut, child: button('part')),
            button('last'),
          ],
        ),
      ),
    );
  }

  bool hasFocus(WidgetTester tester, String name) =>
      Focus.of(tester.element(find.text(name))).hasPrimaryFocus;

  testWidgets('can be used like any other part at first', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, isOut: false);

    await tester.tap(find.text('part'));
    expect(pressed, ['part']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(hasFocus(tester, 'part'), isTrue);
    expect(find.semantics.byLabel('part'), findsOne);
    semantics.dispose();
  });

  testWidgets('keeps its place, but nobody finds it any more', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, isOut: false);
    final place = tester.getRect(find.text('part'));

    await pump(tester, isOut: true);
    expect(tester.getRect(find.text('part')), place);
    await tester.tapAt(place.center);
    expect(pressed, isEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(hasFocus(tester, 'last'), isTrue);
    expect(find.semantics.byLabel('part'), findsNothing);
    semantics.dispose();
  });

  testWidgets('gives the focus back to the control that had it before', (
    tester,
  ) async {
    await pump(tester, isOut: false);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    expect(hasFocus(tester, 'part'), isTrue);

    await pump(tester, isOut: true);
    await tester.pump();

    expect(hasFocus(tester, 'first'), isTrue);
  });
}
