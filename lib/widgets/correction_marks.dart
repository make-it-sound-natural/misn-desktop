import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/utils/marked_text.dart';
import 'package:make_it_sound_natural/widgets/pen_stroke.dart';

/// Colours of [CorrectionMarks].
typedef CorrectionMarkColors = ({Color field, Color selection, Color pen});

/// Paints around the words of its child what an editor would draw: a field
/// behind every added word and a stroke of the pen over every removed one.
///
/// It paints the selection too, because that leaves the removed words out.
class CorrectionMarks extends SingleChildRenderObjectWidget {
  /// Marks [text], which [child] shows letter for letter, in lines of the same
  /// height.
  const CorrectionMarks({
    required this.text,
    required this.fontSize,
    required this.drawn,
    required this.selection,
    required this.colors,
    required RichText super.child,
    super.key,
  });

  /// How long it takes to draw the strokes, one after the other.
  static final Duration drawingTime = _untilFirst + _untilLast + _oneStroke;

  /// What the child shows.
  final MarkedText text;

  /// Size of the letters, with the size that macOS asks for.
  final double fontSize;

  /// How much of [drawingTime] is over: from 0, without strokes, to 1.
  final double drawn;

  /// Knows what is selected in the child.
  final SelectionHandler selection;

  /// Of the fields, of the selection, and of the pen.
  final CorrectionMarkColors colors;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderMarks(
    text: text,
    fontSize: fontSize,
    drawn: drawn,
    selection: selection,
    colors: colors,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderMarks)
      ..text = text
      ..fontSize = fontSize
      ..drawn = drawn
      ..selection = selection
      ..colors = colors;
  }
}

/// One stroke of the pen, and the place where it begins.
typedef _Stroke = ({Path path, double start});

/// Asks the text for the places of its words once after every layout and paints
/// from that until the next one.
class _RenderMarks extends RenderProxyBox {
  _RenderMarks({
    required MarkedText text,
    required double fontSize,
    required double drawn,
    required this.selection,
    required CorrectionMarkColors colors,
  }) : _text = text,
       _fontSize = fontSize,
       _drawn = drawn,
       _colors = colors;

  /// Is asked when this is painted. That happens after every change of the
  /// selection: the child then needs a new picture, and it is part of this one.
  SelectionHandler selection;

  List<RRect>? _fields;
  List<_Stroke>? _strokes;

  MarkedText get text => _text;
  MarkedText _text;
  set text(MarkedText value) {
    if (value == _text) return;
    _text = value;
    markNeedsLayout();
  }

  double get fontSize => _fontSize;
  double _fontSize;
  set fontSize(double value) {
    if (value == _fontSize) return;
    _fontSize = value;
    markNeedsLayout();
  }

  double get drawn => _drawn;
  double _drawn;
  set drawn(double value) {
    if (value == _drawn) return;
    _drawn = value;
    markNeedsPaint();
  }

  CorrectionMarkColors get colors => _colors;
  CorrectionMarkColors _colors;
  set colors(CorrectionMarkColors value) {
    if (value == _colors) return;
    _colors = value;
    markNeedsPaint();
  }

  RenderParagraph get _paragraph => child! as RenderParagraph;

  // While the text scrolls it only moves, and while the pen draws nothing
  // around it has to be painted.
  @override
  bool get isRepaintBoundary => true;

  @override
  void performLayout() {
    super.performLayout();
    _fields = null;
    _strokes = null;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final behind = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    final field = Paint()..color = colors.field;
    for (final place in _fields ??= _placeFields()) {
      behind.drawRRect(place, field);
    }
    final selected = Paint()..color = colors.selection;
    for (final place in _placeSelection()) {
      behind.drawRect(place, selected);
    }
    behind.restore();

    super.paint(context, offset);

    final over = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    final pen = Paint()..color = colors.pen;
    final strokes = _strokes ??= _placeStrokes();
    for (final (index, (:path, :start)) in strokes.indexed) {
      final share = _shareOf(index / strokes.length, drawn);
      if (share == 0) break;
      over
        ..save()
        ..translate(start, 0)
        ..scale(share, 1)
        ..translate(-start, 0)
        ..drawPath(path, pen)
        ..restore();
    }
    over.restore();
  }

  /// One field for every line on which an added piece stands.
  List<RRect> _placeFields() {
    final beside = 0.2 * fontSize;
    final above = 0.08 * fontSize;
    final radius = Radius.circular(0.35 * fontSize);
    return [
      for (final (:kind, :start, :text) in text.pieces)
        if (kind == MarkedKind.added)
          for (final line in _linesOf(start, start + text.length))
            if (_lettersIn(line) case final letters)
              RRect.fromLTRBR(
                letters.left - beside,
                letters.top - above,
                letters.right + beside,
                letters.bottom + above,
                radius,
              ),
    ];
  }

  /// One stroke for every line on which a removed piece stands.
  List<_Stroke> _placeStrokes() {
    final isRtl = _paragraph.textDirection == TextDirection.rtl;
    final strokes = <_Stroke>[];
    for (final (:kind, :start, :text) in text.pieces) {
      if (kind != MarkedKind.removed) continue;
      // In Arabic the joins of the letters lie lower than the middle, and a
      // line through them would hide the word.
      final height = _arabic.hasMatch(text) ? 0.52 : 0.58;
      for (final line in _linesOf(start, start + text.length)) {
        final letters = _lettersIn(line);
        final left = letters.left - _strokeBeside;
        final right = letters.right + _strokeBeside;
        final seed = strokes.length.toDouble();
        final points = penLevel(
          left,
          right,
          letters.top + letters.height * height,
          seed: seed,
          lean: 1.5 + penChance(seed),
        );
        strokes.add((
          path: penStroke(points, math.max(2, letters.height * 0.11)),
          start: isRtl ? right : left,
        ));
      }
    }
    return strokes;
  }

  /// The selected words without the removed ones, as high as their lines.
  List<Rect> _placeSelection() {
    final range = selection.getSelection();
    if (range == null) return const [];
    final selected = TextSelection(
      baseOffset: range.startOffset,
      extentOffset: range.endOffset,
    );
    final places = <Rect>[];
    var from = selected.start;
    void selectTo(int end) {
      if (from >= end) return;
      for (final line in _linesOf(from, end)) {
        places.add(
          Rect.fromLTRB(line.left, _topOf(line), line.right, line.bottom),
        );
      }
    }

    for (final (:kind, :start, :text) in text.pieces) {
      if (kind != MarkedKind.removed && kind != MarkedKind.gap) continue;
      selectTo(math.min(start, selected.end));
      from = math.max(from, start + text.length);
    }
    selectTo(selected.end);
    return places;
  }

  /// The room that the text between two places takes: one box for every line,
  /// and more where the reading direction changes within a line.
  List<Rect> _linesOf(int start, int end) {
    final boxes = [
      for (final box in _paragraph.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
        boxHeightStyle: ui.BoxHeightStyle.max,
      ))
        // A line break takes no room.
        if (box.right > box.left) box.toRect(),
    ]..sort(_inReadingOrder);
    final lines = <Rect>[];
    for (final box in boxes) {
      final last = lines.lastOrNull;
      if (last != null && last.top == box.top && box.left - last.right < 0.5) {
        lines.last = last.expandToInclude(box);
      } else {
        lines.add(box);
      }
    }
    return lines;
  }

  /// Where [line] really begins. Every line is made a whole number of pixels
  /// high, and the boxes leave out what is added for that above the letters.
  double _topOf(Rect line) => line.bottom - line.height.roundToDouble();

  /// The part of [line] from the top of the tallest letters to the bottom of
  /// the lowest ones.
  Rect _lettersIn(Rect line) {
    final above = _lettersAbove * fontSize;
    final below = _lettersBelow * fontSize;
    // Letters stand on whole pixels, counted from the top of their line. The
    // marks have to do the same, or they lie beside the letters.
    final leading = (line.height - above - below) / 2;
    final baseline = _topOf(line) + (leading + above).roundToDouble();
    return Rect.fromLTRB(
      line.left,
      baseline - above,
      line.right,
      baseline + below,
    );
  }
}

int _inReadingOrder(Rect a, Rect b) =>
    a.top == b.top ? a.left.compareTo(b.left) : a.top.compareTo(b.top);

/// How much of a stroke is drawn when [drawn] of the drawing time is over.
/// [turn] is 0 for the first stroke and close to 1 for the last one.
double _shareOf(double turn, double drawn) {
  final time =
      CorrectionMarks.drawingTime * drawn - _untilFirst - _untilLast * turn;
  return Curves.easeOut.transform(
    (time.inMicroseconds / _oneStroke.inMicroseconds).clamp(0, 1),
  );
}

// First the text comes to its place, then the pen begins.
const Duration _untilFirst = AppMotion.move;
const Duration _untilLast = Duration(milliseconds: 300);
const Duration _oneStroke = Duration(milliseconds: 160);

/// How far the letters of the font reach above and below the line on which they
/// stand, as shares of the font size.
const double _lettersAbove = 0.935;
const double _lettersBelow = 0.25;

/// How far a stroke goes beyond the word at both ends.
const double _strokeBeside = 1.5;

final _arabic = RegExp(r'\p{Script=Arabic}', unicode: true);
