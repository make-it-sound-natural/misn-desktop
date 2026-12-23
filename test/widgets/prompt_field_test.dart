import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/widgets/prompt_field.dart';

import 'control_harness.dart';

final Finder _box = find.byType(PromptField);

void main() {
  final picture = GlobalKey();
  late TextEditingController text;
  late FocusNode focus;

  setUp(() {
    text = TextEditingController(
      text: [for (var i = 1; i <= 80; i++) 'Rule $i: be brief.'].join('\n'),
    );
    focus = FocusNode();
  });

  tearDown(() {
    text.dispose();
    focus.dispose();
  });

  Future<void> pump(WidgetTester tester) => pumpControl(
    tester,
    SizedBox(
      width: 580,
      height: 280,
      child: RepaintBoundary(
        key: picture,
        child: PromptField(
          controller: text,
          focusNode: focus,
          label: 'Rules',
          hint: 'Write some rules',
        ),
      ),
    ),
  );

  double scrolled(WidgetTester tester) => tester
      .state<EditableTextState>(find.byType(EditableText))
      .renderEditable
      .offset
      .pixels;

  /// The points close to each edge of the box, where no line stands.
  Map<String, Offset> margins(WidgetTester tester) {
    final box = tester.getRect(_box);
    return {
      'above': box.topCenter + const Offset(0, 4),
      'below': box.bottomCenter - const Offset(0, 4),
      'left': box.centerLeft + const Offset(4, 0),
      'right': box.centerRight - const Offset(4, 0),
    };
  }

  /// Scrolls with the mouse wheel over [at], by [distance].
  Future<void> scroll(WidgetTester tester, Offset at, double distance) async {
    final mouse = TestPointer(2, PointerDeviceKind.mouse)..hover(at);
    await tester.sendEventToBinding(mouse.scroll(Offset(0, distance)));
    await tester.pump();
  }

  /// Whether a letter reaches into the first [height] points of the box.
  Future<bool> hasLetterAbove(WidgetTester tester, int height) async {
    final boundary =
        picture.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final bytes = await tester.runAsync(() async {
      final image = await boundary.toImage();
      final data = await image.toByteData();
      image.dispose();
      return data!;
    });
    final width = boundary.size.width.toInt();
    // The corners are transparent.
    for (var x = 30; x < width - 30; x++) {
      for (var y = 0; y < height; y++) {
        if (bytes!.getUint8((y * width + x) * 4) < 100) return true;
      }
    }
    return false;
  }

  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  testWidgets('its lines run to the edge of the box while they scroll', (
    tester,
  ) async {
    await pump(tester);
    expect(await hasLetterAbove(tester, 14), isFalse);

    await scroll(tester, tester.getCenter(_box), 14);
    expect(await hasLetterAbove(tester, 14), isTrue);
  });

  testWidgets('scrolls under the pointer up to its edges', (tester) async {
    await pump(tester);

    for (final MapEntry(key: side, value: at) in margins(tester).entries) {
      final before = scrolled(tester);
      await scroll(tester, at, 50);
      expect(scrolled(tester), before + 50, reason: side);
    }
  }, variant: macOS);

  testWidgets('a click beside the lines goes to the nearest one', (
    tester,
  ) async {
    text.text = 'one\ntwo';
    await pump(tester);
    final box = tester.getRect(_box);

    for (final (at, offset) in [
      (box.topLeft + const Offset(6, 6), 0),
      (box.bottomRight - const Offset(6, 6), 'one\ntwo'.length),
      (Offset(box.left + 4, box.top + 48), 'one\n'.length),
    ]) {
      await tester.tapAt(at, kind: PointerDeviceKind.mouse);
      await tester.pump(const Duration(seconds: 1));
      expect(focus.hasFocus, isTrue);
      expect(text.selection.isCollapsed, isTrue);
      expect(text.selection.extentOffset, offset);
    }
  }, variant: macOS);

  testWidgets('shows the pointer for text up to its edges', (tester) async {
    await pump(tester);
    final mouse = await addMouse(tester);

    for (final MapEntry(key: side, value: at) in margins(tester).entries) {
      await mouse.moveTo(at);
      await tester.pump();
      expect(
        RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1),
        SystemMouseCursors.text,
        reason: side,
      );
    }
  }, variant: macOS);

  testWidgets('its scrollbar stands beside the text and can be dragged', (
    tester,
  ) async {
    await pump(tester);
    final box = tester.getRect(_box);
    final mouse = await addMouse(tester);
    final thumb = box.topRight + const Offset(-9, 24);
    // It shows up when the text scrolls.
    await scroll(tester, box.center, 1);
    await tester.pump(const Duration(milliseconds: 400));

    await mouse.moveTo(thumb);
    await tester.pump();
    await mouse.down(thumb);
    await tester.pump();
    await mouse.moveBy(const Offset(0, 5));
    await tester.pump();
    await mouse.moveBy(const Offset(0, 40));
    await tester.pump();
    await mouse.up();
    await tester.pumpAndSettle();

    expect(scrolled(tester), greaterThan(150));
    expect(text.selection.isCollapsed, isTrue);
  }, variant: macOS);

  testWidgets('an empty box says what to write', (tester) async {
    text.clear();
    await pump(tester);

    expect(find.text('Write some rules'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Write some rules')).dx,
      moreOrLessEquals(tester.getTopLeft(_box).dx + 20, epsilon: 0.6),
    );
  });
}
