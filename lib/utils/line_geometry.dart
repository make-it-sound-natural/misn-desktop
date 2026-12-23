import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/rendering.dart';

/// How far the letters of the font reach above and below the line on which they
/// stand, as shares of the font size.
const double _lettersAbove = 0.935;
const double _lettersBelow = 0.25;

/// Where a printed line really begins.
///
/// [line] is its box after [BoxHeightStyle.max], in a text that keeps all lines
/// equally high with a strut. The engine makes every line a whole number of
/// pixels high, and the box leaves out what was added for that at the top.
double topOfLine(Rect line) => line.bottom - line.height.roundToDouble();

/// The part of a printed [line], see [topOfLine], from the top of the tallest
/// letters to the bottom of the lowest ones.
///
/// Letters stand on whole pixels, counted from the top of their line. What is
/// painted around them has to do the same, or it lies beside them.
Rect lettersOfLine(Rect line, double fontSize) {
  final above = _lettersAbove * fontSize;
  final below = _lettersBelow * fontSize;
  final leading = (line.height - above - below) / 2;
  final baseline = topOfLine(line) + (leading + above).roundToDouble();
  return Rect.fromLTRB(
    line.left,
    baseline - above.roundToDouble(),
    line.right,
    baseline + below.roundToDouble(),
  );
}

/// The [lettersOfLine] of every line that a text [field] prints, counted from
/// the beginning of its text. Lines without letters are left out.
List<Rect> lettersOfField(RenderEditable field, double fontSize) {
  // The end of a line stays free for the cursor and one pixel before it.
  final width = math.max<double>(0, field.size.width - field.cursorWidth - 1);
  // The field itself only tells how it would paint a selection, and that goes
  // on behind the last word of a line.
  final printed = TextPainter(
    text: field.text,
    textDirection: field.textDirection,
    textScaler: field.textScaler,
    strutStyle: field.strutStyle,
  )..layout(minWidth: width, maxWidth: width);
  final lines = <Rect>[];
  for (final box in printed.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: field.plainText.length),
    boxHeightStyle: BoxHeightStyle.max,
  )) {
    final part = box.toRect();
    if (lines.lastOrNull case final line? when line.top == part.top) {
      lines.last = line.expandToInclude(part);
    } else {
      lines.add(part);
    }
  }
  printed.dispose();
  return [
    for (final line in lines)
      if (line.width > 1) lettersOfLine(line, fontSize),
  ];
}
