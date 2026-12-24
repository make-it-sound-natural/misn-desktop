import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_splitter.dart';

import 'control_harness.dart';

void main() {
  testWidgets('follows the pointer from the first pixel on', (tester) async {
    await pumpControl(tester, const _Fields());
    final start = tester.getCenter(find.byType(AppSplitter));
    final mouse = await addMouse(tester);
    await mouse.moveTo(start);

    await mouse.down(start);
    for (final way in [30.0, -45.0, 80.0]) {
      await mouse.moveTo(start + Offset(way, 200));
      await tester.pump();
      expect(
        tester.getCenter(find.byType(AppSplitter)).dx,
        moreOrLessEquals(start.dx + way, epsilon: 0.01),
      );
    }
    await mouse.up();
    await tester.pumpAndSettle();

    expect(
      tester.getCenter(find.byType(AppSplitter)).dx,
      moreOrLessEquals(start.dx + 80, epsilon: 0.01),
    );
  });

  testWidgets('stops at the ends and comes back with the pointer', (
    tester,
  ) async {
    await pumpControl(tester, const _Fields());
    final start = tester.getCenter(find.byType(AppSplitter));

    final finger = await tester.startGesture(
      start,
      kind: PointerDeviceKind.mouse,
    );
    await finger.moveTo(start + const Offset(700, 0));
    await tester.pump();
    expect(_share(tester), 0.72);

    await finger.moveTo(start - const Offset(700, 0));
    await tester.pump();
    expect(_share(tester), 0.35);

    await finger.moveTo(start);
    await tester.pump();
    expect(_share(tester), 0.6);
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a pointer that is a little beside it takes it too', (
    tester,
  ) async {
    await pumpControl(tester, const _Fields());

    for (final way in [-20.0, 20.0]) {
      final before = tester.getRect(find.byType(AppSplitter));
      final beside = way < 0 ? before.left - 3 : before.right + 3;
      await tester.dragFrom(
        Offset(beside, before.center.dy),
        Offset(way, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();

      expect(
        tester.getRect(find.byType(AppSplitter)).left,
        moreOrLessEquals(before.left + way, epsilon: 0.01),
      );
    }
  });

  testWidgets('a pointer farther away does not', (tester) async {
    await pumpControl(tester, const _Fields());
    final handle = tester.getRect(find.byType(AppSplitter));

    for (final x in [handle.left - 5, handle.right + 5]) {
      await tester.dragFrom(
        Offset(x, handle.center.dy),
        const Offset(-40, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(_share(tester), 0.6);
    }
  });

  testWidgets('a double click puts it back', (tester) async {
    await pumpControl(tester, const _Fields(initial: 0.4));
    final handle = find.byType(AppSplitter);

    await tester.tap(handle, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(handle, kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();

    expect(_share(tester), 0.6);
  });

  testWidgets('the arrow keys move it', (tester) async {
    await pumpControl(tester, const _Fields());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_share(tester), moreOrLessEquals(0.57));

    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(_share(tester), moreOrLessEquals(0.63));

    for (var i = 0; i < 10; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
    }
    expect(_share(tester), 0.72);
  });

  testWidgets('its focus ring lies around the short line, not around the room '
      'that the pointer has', (tester) async {
    InputModality.ensureListening();
    await pumpControl(tester, const _Fields());
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();

    final ring = find.descendant(
      of: find.byType(AppSplitter),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is DecoratedBox &&
            widget.decoration is ShapeDecoration &&
            ((widget.decoration as ShapeDecoration).shape as AppRingShape)
                    .side
                    .width ==
                AppRingShape.width,
      ),
    );
    final handle = tester.getRect(find.byType(AppSplitter));
    expect(handle.size, const Size(AppSplitter.width, 300));
    expect(
      tester.getRect(ring),
      Rect.fromCenter(center: handle.center, width: 4, height: 32),
    );
  });

  testWidgets('is mirrored in a right-to-left language', (tester) async {
    await pumpControl(tester, const _Fields(), locale: const Locale('ar'));
    final start = tester.getCenter(find.byType(AppSplitter));

    await tester.dragFrom(
      start,
      const Offset(50, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    expect(
      tester.getCenter(find.byType(AppSplitter)).dx,
      moreOrLessEquals(start.dx + 50, epsilon: 0.01),
    );
    expect(_share(tester), lessThan(0.6));

    final before = _share(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(_share(tester), greaterThan(before));
  });

  testWidgets('keeps its cursor while the pointer runs ahead', (tester) async {
    await pumpControl(tester, const _Fields());
    final start = tester.getCenter(find.byType(AppSplitter));
    final mouse = await addMouse(tester);
    await mouse.moveTo(start);
    await tester.pump();
    expect(_cursor, SystemMouseCursors.resizeLeftRight);

    await mouse.down(start);
    await mouse.moveTo(start + const Offset(300, 0));
    await tester.pump();
    expect(_cursor, SystemMouseCursors.resizeLeftRight);

    await mouse.up();
    await tester.pumpAndSettle();
    expect(_cursor, isNot(SystemMouseCursors.resizeLeftRight));
  });

  testWidgets('a screen reader can move it', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpControl(tester, const _Fields());
    final handle = find.bySemanticsLabel('Resize fields');

    expect(
      tester.getSemantics(handle),
      matchesSemantics(
        label: 'Resize fields',
        value: '60%',
        increasedValue: '63%',
        decreasedValue: '57%',
        isSlider: true,
        isFocusable: true,
        hasIncreaseAction: true,
        hasDecreaseAction: true,
        hasFocusAction: true,
      ),
    );

    tester.semantics.increase(find.semantics.byLabel('Resize fields'));
    await tester.pump();
    expect(_share(tester), moreOrLessEquals(0.63));
    semantics.dispose();
  });

  testWidgets('tells once where a movement has ended', (tester) async {
    final ends = <double>[];
    await pumpControl(tester, _Fields(onChangeEnd: ends.add));
    final mouse = await tester.startGesture(
      tester.getCenter(find.byType(AppSplitter)),
      kind: PointerDeviceKind.mouse,
    );
    for (var i = 0; i < 20; i++) {
      await mouse.moveBy(const Offset(-5, 0));
      await tester.pump();
    }
    // The last movement and the end come in the same frame.
    await mouse.moveBy(const Offset(-5, 0));
    expect(ends, isEmpty);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(ends, [moreOrLessEquals(0.495)]);

    await tester.tap(find.byType(AppSplitter), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(ends, hasLength(1), reason: 'a click moves nothing');

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(ends.last, moreOrLessEquals(0.525));

    await tester.tap(find.byType(AppSplitter), kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(find.byType(AppSplitter), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    expect(ends.last, 0.6);
    expect(ends, hasLength(3));
  });

  testWidgets('can go away while it is being dragged', (tester) async {
    await pumpControl(tester, const _Fields());
    final finger = await tester.startGesture(
      tester.getCenter(find.byType(AppSplitter)),
      kind: PointerDeviceKind.mouse,
    );
    await finger.moveBy(const Offset(40, 0));
    await tester.pump();

    await pumpControl(tester, const SizedBox());
    await finger.up();
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

double _share(WidgetTester tester) =>
    tester.widget<AppSplitter>(find.byType(AppSplitter)).value;

MouseCursor? get _cursor =>
    RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);

/// Two fields with the handle between them.
class _Fields extends StatefulWidget {
  const _Fields({this.initial = 0.6, this.onChangeEnd});

  final double initial;
  final ValueChanged<double>? onChangeEnd;

  @override
  State<_Fields> createState() => _FieldsState();
}

class _FieldsState extends State<_Fields> {
  late double _share = widget.initial;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 1012,
    height: 300,
    child: LayoutBuilder(
      builder: (context, constraints) {
        final extent = constraints.maxWidth - AppSplitter.width;
        return Stack(
          children: [
            PositionedDirectional(
              start: 0,
              top: 0,
              bottom: 0,
              width: extent * _share,
              child: const ColoredBox(color: Colors.white),
            ),
            PositionedDirectional(
              end: 0,
              top: 0,
              bottom: 0,
              width: extent * (1 - _share),
              child: const ColoredBox(color: Colors.white),
            ),
            PositionedDirectional(
              start: extent * _share,
              top: 0,
              bottom: 0,
              child: AppSplitter(
                value: _share,
                min: 0.35,
                max: 0.72,
                initialValue: 0.6,
                extent: extent,
                semanticLabel: 'Resize fields',
                onChanged: (value) => setState(() => _share = value),
                onChangeEnd: widget.onChangeEnd,
              ),
            ),
          ],
        );
      },
    ),
  );
}
