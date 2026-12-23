import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/utils/line_geometry.dart';

TextStyle _style(double fontSize, double height) => TextStyle(
  fontFamily: AppFonts.family,
  fontSize: fontSize,
  height: height,
  letterSpacing: 0,
  leadingDistribution: TextLeadingDistribution.even,
);

/// The lowest row with ink between two rows, in an [image] of [width].
int _lowestInk(
  ByteData image,
  int width, {
  required int from,
  required int to,
}) {
  for (var y = to - 1; y >= from; y--) {
    for (var x = 0; x < width; x++) {
      if (image.getUint8((y * width + x) * 4 + 3) > 100) return y;
    }
  }
  return -1;
}

Future<RenderEditable> _pumpField(
  WidgetTester tester, {
  required TextEditingController controller,
  required double width,
  TextDirection direction = TextDirection.ltr,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Material(
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: 500,
            child: TextField(
              controller: controller,
              style: _style(14, 1.5),
              textDirection: direction,
              expands: true,
              maxLines: null,
            ),
          ),
        ),
      ),
    ),
  );
  return tester
      .state<EditableTextState>(find.byType(EditableText))
      .renderEditable;
}

/// The lines of [field] as its cursor goes through them.
List<({double left, double right, double middle})> _linesOfCursor(
  RenderEditable field,
) {
  final text = field.plainText;
  // The cursor stands behind the place that it marks.
  double placeOf(Rect cursor) =>
      field.textDirection == TextDirection.rtl ? cursor.right : cursor.left;
  final lines = <({double left, double right, double middle})>[];
  for (var offset = 0; offset < text.length;) {
    final line = field.getLineAtOffset(TextPosition(offset: offset));
    final isWrapped = line.end < text.length && text[line.end] != '\n';
    final cursors = [
      for (var i = line.start; i < line.end; i++)
        field.getLocalRectForCaret(TextPosition(offset: i)),
      field.getLocalRectForCaret(
        TextPosition(
          offset: line.end,
          affinity: isWrapped ? TextAffinity.upstream : TextAffinity.downstream,
        ),
      ),
    ];
    if (cursors.length > 1) {
      lines.add((
        left: cursors.map(placeOf).reduce(math.min),
        right: cursors.map(placeOf).reduce(math.max),
        middle: cursors.first.center.dy,
      ));
    }
    offset = isWrapped ? line.end : line.end + 1;
  }
  return lines;
}

void main() {
  setUpAll(() async {
    final font = File('assets/fonts/Rubik-Regular.ttf').readAsBytesSync();
    await (FontLoader(
      AppFonts.family,
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  test('letters stand where it says', () async {
    for (final height in [1.5, 1.75]) {
      for (var fontSize = 12.0; fontSize <= 24; fontSize++) {
        final style = _style(fontSize, height);
        final text = TextPainter(
          text: TextSpan(
            text: 'H\nH\nH',
            style: style.copyWith(color: const Color(0xFF000000)),
          ),
          textDirection: TextDirection.ltr,
          strutStyle: StrutStyle.fromTextStyle(style, forceStrutHeight: true),
        )..layout();
        final width = text.width.ceil();
        final recorder = ui.PictureRecorder();
        text.paint(Canvas(recorder), Offset.zero);
        final image = await recorder.endRecording().toImage(
          width,
          text.height.ceil(),
        );
        final pixels = (await image.toByteData())!;

        for (var line = 0; line < 3; line++) {
          final box = text
              .getBoxesForSelection(
                TextSelection(baseOffset: line * 2, extentOffset: line * 2 + 1),
                boxHeightStyle: ui.BoxHeightStyle.max,
              )
              .single
              .toRect();
          final lowestInk = _lowestInk(
            pixels,
            width,
            from: topOfLine(box).round(),
            to: box.bottom.round(),
          );
          // An H stands on the line, below which others reach a quarter of the
          // font size.
          expect(
            lettersOfLine(box, fontSize).bottom,
            lowestInk + 1 + (0.25 * fontSize).round(),
            reason: 'line $line with $fontSize px and a height of $height',
          );
        }
        text.dispose();
      }
    }
  });

  testWidgets('finds the lines that a field prints', (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    const english =
        'Hi team,\n\nI want to share a short update about the migration. We '
        'already moved around 80% of customers to the new billing.\n\n'
        '   Bye  \n';
    const arabic =
        'مرحبًا، لقد أتممت التعديلات المطلوبة. يُرجى مراجعتها عندما يسمح وقتك. '
        'وأقترح أيضًا تأجيل الإصدار.';

    for (final (text, direction) in [
      (english, TextDirection.ltr),
      (arabic, TextDirection.rtl),
    ]) {
      controller.text = text;
      for (final width in [600.0, 333.3, 180.0]) {
        final field = await _pumpField(
          tester,
          controller: controller,
          width: width,
          direction: direction,
        );

        final lines = lettersOfField(field, 14);

        final expected = _linesOfCursor(field);
        expect(lines, hasLength(expected.length));
        for (final (index, line) in lines.indexed) {
          final (:left, :right, :middle) = expected[index];
          // A space at the end of a line may hang over the edge of the field,
          // where the cursor does not go.
          expect(math.max(0, line.left), closeTo(left, 2));
          expect(line.right, closeTo(right, 1));
          expect(line.center.dy, closeTo(middle, 1));
        }
      }
    }
  });
}
