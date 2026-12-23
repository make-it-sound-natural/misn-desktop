import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';

void main() {
  /// Thirty buttons, of which about six are in view.
  Future<void> pumpButtons(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      builder: (context, app) => AppFocusGroup(child: app!),
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          height: 300,
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (var i = 0; i < 30; i++)
                  SizedBox(
                    height: 50,
                    child: TextButton(onPressed: () {}, child: Text('$i')),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Future<void> scroll(WidgetTester tester, double by) async {
    tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: tester.getCenter(find.byType(SingleChildScrollView)),
        scrollDelta: Offset(0, by),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The words on the button with the focus, and where it stands.
  (String, Rect) focused(WidgetTester tester) {
    final button = find.ancestor(
      of: find.byWidget(
        tester.binding.focusManager.primaryFocus!.context!.widget,
      ),
      matching: find.byType(TextButton),
    );
    final words = find.descendant(of: button, matching: find.byType(Text));
    return (tester.widget<Text>(words).data!, tester.getRect(button));
  }

  Future<void> tab(WidgetTester tester, {bool isBack = false}) async {
    if (isBack) await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (isBack) await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
  }

  testWidgets('Tab shows a control that has been scrolled away', (
    tester,
  ) async {
    await pumpButtons(tester);
    await scroll(tester, 700);

    await tab(tester);

    final (words, place) = focused(tester);
    expect(words, '0');
    expect(place.top, 0);

    await tab(tester);
    await scroll(tester, 700);
    await tab(tester);

    final (next, nextPlace) = focused(tester);
    expect(next, '2');
    expect(nextPlace.top, greaterThanOrEqualTo(0));
    expect(nextPlace.bottom, lessThanOrEqualTo(300));
  });

  testWidgets('the control with the focus keeps away from the faded edges', (
    tester,
  ) async {
    await pumpButtons(tester);

    for (var i = 0; i < 12; i++) {
      await tab(tester);
    }
    expect(focused(tester).$1, '11');
    expect(focused(tester).$2.bottom, lessThanOrEqualTo(300 - 28));

    for (var i = 0; i < 8; i++) {
      await tab(tester, isBack: true);
    }
    expect(focused(tester).$1, '3');
    expect(focused(tester).$2.top, greaterThanOrEqualTo(28));
  });

  testWidgets('the ring of the control with the focus is not faded', (
    tester,
  ) async {
    const ring = AppRingShape.usualGap + AppRingShape.width;
    await pumpButtons(tester);

    for (var i = 0; i < 12; i++) {
      await tab(tester);
    }
    expect(
      focused(tester).$2.inflate(ring).bottom,
      lessThanOrEqualTo(300 - AppScrollEdges.below),
    );

    for (var i = 0; i < 8; i++) {
      await tab(tester, isBack: true);
    }
    expect(
      focused(tester).$2.inflate(ring).top,
      greaterThanOrEqualTo(AppScrollEdges.above),
    );
  });

  testWidgets('a control in view does not move', (tester) async {
    await pumpButtons(tester);
    await scroll(tester, 20);
    final before = tester.getTopLeft(find.text('2'));

    await tab(tester);
    await tab(tester);
    await tab(tester);

    expect(focused(tester).$1, '2');
    expect(tester.getTopLeft(find.text('2')).dy, before.dy + 20);
  });
}
