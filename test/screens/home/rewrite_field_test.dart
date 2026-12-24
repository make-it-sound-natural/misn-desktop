import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_field.dart';
import 'package:make_it_sound_natural/theme/app_cursor.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

import 'home_test_support.dart';

void main() {
  Future<TextEditingController> pumpField(
    WidgetTester tester, {
    String text = '',
    String placeholder = 'Details',
    Size size = const Size(420, 300),
    bool isTailAtEnd = false,
    TextDirection? textDirection,
  }) async {
    final controller = TextEditingController(text: text);
    addTearDown(controller.dispose);
    await pumpInApp(
      tester,
      Scaffold(
        body: Center(
          child: SizedBox.fromSize(
            size: size,
            child: RewriteField(
              label: 'Context (optional)',
              labelWithText: 'Context',
              placeholder: placeholder,
              controller: controller,
              onClear: controller.clear,
              isTailAtEnd: isTailAtEnd,
              note: const Text('Note'),
            ),
          ),
        ),
      ),
      textDirection: textDirection,
    );
    return controller;
  }

  TextField fieldOf(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField));

  /// The colours of the window as it is drawn now.
  Future<Color Function(Offset point)> colorsOf(WidgetTester tester) async {
    const scale = 2;
    final view = tester.binding.renderViews.single;
    final (width, pixels) = (await tester.runAsync(() async {
      final image = await (view.debugLayer! as OffsetLayer).toImage(
        Offset.zero & view.size,
        pixelRatio: scale.toDouble(),
      );
      final data = (await image.toByteData())!;
      final width = image.width;
      image.dispose();
      return (width, data);
    }))!;
    return (Offset point) {
      final (x, y) = ((point.dx * scale).floor(), (point.dy * scale).floor());
      final i = 4 * (y * width + x);
      return Color.fromARGB(
        pixels.getUint8(i + 3),
        pixels.getUint8(i),
        pixels.getUint8(i + 1),
        pixels.getUint8(i + 2),
      );
    };
  }

  testWidgets('can be emptied only when there is a text', (tester) async {
    final controller = await pumpField(tester);
    expect(find.text('Clear'), findsNothing);
    expect(find.text('Context (optional)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'For a client');
    await tester.pump();
    expect(find.text('Context'), findsOneWidget);

    await tester.tap(find.text('Clear'));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(find.text('Clear'), findsNothing);
    expect(fieldOf(tester).focusNode!.hasPrimaryFocus, isTrue);
  });

  testWidgets('its name gives it the focus', (tester) async {
    await pumpField(tester);
    await tester.tap(find.text('Context (optional)'));
    await tester.pump();

    expect(fieldOf(tester).focusNode!.hasFocus, isTrue);
  });

  for (final (direction, text) in [
    (TextDirection.ltr, 'For a client'),
    (TextDirection.rtl, 'لعميل'),
  ]) {
    testWidgets('its text starts below its name, ${direction.name}', (
      tester,
    ) async {
      await pumpField(tester, text: text, textDirection: direction);

      final field = tester.allRenderObjects.whereType<RenderEditable>().single;
      final letter = field
          .getBoxesForSelection(
            const TextSelection(baseOffset: 0, extentOffset: 1),
          )
          .single;
      final start = field.localToGlobal(Offset(letter.start, 0)).dx;
      final name = tester.getRect(find.text('Context'));
      expect(
        start,
        moreOrLessEquals(
          direction == TextDirection.ltr ? name.left : name.right,
          epsilon: 0.01,
        ),
      );
    });
  }

  testWidgets('its text stands still when the placeholder needs more lines '
      'than there are', (tester) async {
    final placeholder = 'What the model does not know. ' * 9;
    await pumpField(
      tester,
      placeholder: placeholder,
      size: const Size(300, 170),
    );
    final top = tester.getRect(find.byType(TextField)).top + 4;
    expect(tester.getRect(find.text(placeholder)).top, top);

    await tester.enterText(find.byType(TextField), 'For a client');
    await tester.pump();
    expect(find.text(placeholder), findsNothing);
    expect(tester.getRect(find.byType(EditableText)).top, top);
  });

  testWidgets('goes on with the first letter where a click has begun', (
    tester,
  ) async {
    await pumpField(tester);
    await tester.tapAt(
      tester.getTopLeft(find.text('Details')) + const Offset(4, 8),
    );
    await tester.pump();
    final field = tester.state<EditableTextState>(find.byType(EditableText));
    expect(field.widget.focusNode.hasFocus, isTrue);

    tester.testTextInput.enterText('F');
    await tester.pump();
    expect(find.text('Details'), findsNothing);
    expect(tester.state(find.byType(EditableText)), same(field));
    expect(field.widget.focusNode.hasFocus, isTrue);
  });

  for (final direction in TextDirection.values) {
    testWidgets('its scrollbar stands beside the lines and can be dragged, '
        '${direction.name}', (tester) async {
      final isLtr = direction == TextDirection.ltr;
      await pumpField(
        tester,
        text: (isLtr ? 'a long line ' : 'سطر طويل ') * 200,
        textDirection: direction,
      );
      final field = tester.getRect(find.byType(TextField));
      final lines = tester.getRect(find.byType(EditableText));
      final position = fieldOf(tester).scrollController!.position;
      // It is only there while the text scrolls.
      final wheel = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(field.center);
      await tester.sendEventToBinding(wheel.scroll(const Offset(0, 1)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      late Rect thumb;
      expect(
        tester.renderObject(
          find
              .descendant(
                of: find.byType(Scrollbar),
                matching: find.byType(CustomPaint),
              )
              .first,
        ),
        paints..something((method, arguments) {
          if (method != #drawRRect) return false;
          thumb = (arguments.first as RRect).outerRect.shift(lines.topLeft);
          return true;
        }),
      );
      if (isLtr) {
        expect(thumb.left, greaterThan(lines.right - AppCursor.room));
        expect(thumb.right, field.right - 3);
      } else {
        expect(thumb.right, lessThanOrEqualTo(lines.left));
        expect(thumb.left, field.left + 3);
      }

      await tester.dragFrom(
        thumb.center,
        const Offset(0, 60),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pumpAndSettle();
      expect(position.pixels, greaterThan(200));
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
  }

  testWidgets('no line is cut off before it has faded', (tester) async {
    await pumpField(tester, text: '| ' * 600, size: const Size(420, 176));
    // Now both edges go through the middle of a line, which is 21 px high.
    fieldOf(tester).scrollController!.jumpTo(10);
    await tester.pumpAndSettle();
    final colorAt = await colorsOf(tester);

    final field = tester.getRect(find.byType(TextField));
    final lines = tester.getRect(find.byType(EditableText));
    double darkestAt(double y) => [
      for (var x = lines.left; x < lines.right; x += 0.5)
        colorAt(Offset(x, y)).computeLuminance(),
    ].reduce(math.min);
    final fill = AppPalette.light.mute.computeLuminance();
    expect(darkestAt(lines.top + 3 * 21), lessThan(0.1));
    // They go on into the padding and end with it.
    for (final (inside, end) in [
      (lines.top - 1, field.top + 0.5),
      (lines.bottom + 1, field.bottom - 0.5),
    ]) {
      expect(darkestAt(inside), lessThan(fill - 0.05), reason: 'at $inside');
      expect(darkestAt(end), closeTo(fill, 0.05), reason: 'at $end');
    }
  });

  testWidgets('while somebody types, a line below fades in the padding only', (
    tester,
  ) async {
    await pumpField(tester, text: '| ' * 600, size: const Size(420, 176));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final field = tester.getRect(find.byType(TextField));
    final lines = tester.getRect(find.byType(EditableText));
    final fill = AppPalette.light.mute.computeLuminance();

    // Every part of a line, which is 21 px high, comes to the lower edge once.
    var darkestInside = 1.0;
    for (var offset = 0.0; offset < 21; offset += 3) {
      fieldOf(tester).scrollController!.jumpTo(offset);
      await tester.pumpAndSettle();
      final colorAt = await colorsOf(tester);
      double darkestAt(double y) => [
        for (var x = lines.left; x < lines.right; x += 0.5)
          colorAt(Offset(x, y)).computeLuminance(),
      ].reduce(math.min);
      final end = darkestAt(field.bottom - 0.5);
      expect(end, greaterThan(fill - 0.15), reason: 'scrolled by $offset');
      darkestInside = math.min(darkestInside, darkestAt(lines.bottom - 1));
    }
    // The new line stands there.
    expect(darkestInside, lessThan(0.1));
  });

  for (final isTailAtEnd in [false, true]) {
    testWidgets('its focus frame goes around the tail without a step, at the '
        '${isTailAtEnd ? 'end' : 'start'}', (tester) async {
      await pumpField(tester, isTailAtEnd: isTailAtEnd);
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      final colorAt = await colorsOf(tester);

      // Both corners, from the outer side of the field and from its lower edge.
      final field = tester.getRect(find.byType(RewriteField));
      Color at(double x, double y) => colorAt(
        Offset(
          isTailAtEnd ? field.right - x : field.left + x,
          field.bottom + y,
        ),
      );
      const palette = AppPalette.light;
      for (final (x, y) in [(38.0, -1.0), (38.2, 2.0), (77.0, -1.0)]) {
        expect(at(x, y), palette.ink, reason: 'frame at $x, $y');
      }
      for (final (x, y) in [(36.0, 2.0), (80.0, 1.0)]) {
        expect(at(x, y), palette.page, reason: 'page at $x, $y');
      }
      expect(at(50, -1), palette.mute);
    });
  }

  testWidgets('drops the note when it is low', (tester) async {
    await pumpField(tester);
    expect(find.text('Note'), findsOneWidget);

    await pumpField(tester, size: const Size(420, 170));
    expect(find.text('Note'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a text runs in its own direction', (tester) async {
    await pumpField(tester, text: 'مرحبا بكم');
    expect(fieldOf(tester).textDirection, TextDirection.rtl);

    await pumpField(
      tester,
      text: 'Hello',
      textDirection: TextDirection.rtl,
    );
    expect(fieldOf(tester).textDirection, TextDirection.ltr);

    // The placeholder is a sentence of the app.
    await pumpField(tester, textDirection: TextDirection.rtl);
    expect(fieldOf(tester).textDirection, isNull);
  });
}
