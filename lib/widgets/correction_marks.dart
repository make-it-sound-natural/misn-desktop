import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/line_geometry.dart';
import 'package:make_it_sound_natural/utils/marked_text.dart';
import 'package:make_it_sound_natural/widgets/pen_stroke.dart';

/// Colours of [CorrectionMarks].
typedef CorrectionMarkColors = ({Color field, Color selection, Color pen});

/// Colour of the removed words. The grey of other quiet words would be too
/// pale on the deeper field of an applied card.
Color inkOfRemoved(AppPalette palette) =>
    Color.lerp(palette.dim, palette.ink, 0.15)!;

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

  /// All letters. The paragraph would look through every piece for each one.
  String? _letters;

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
    _letters = null;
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
      drawPenStroke(over, path, pen, start: start, share: share);
    }
    over.restore();
  }

  /// One field for every line on which an added piece stands.
  List<RRect> _placeFields() => [
    for (final piece in text.pieces)
      if (piece.kind == MarkedKind.added)
        for (final line in _wordsOf(piece)) _placeField(piece, line),
  ];

  /// The field behind a [line] of an added [piece].
  ///
  /// It goes into the space beside the words. Where a letter stands instead, as
  /// before a comma, only the edge is left that has room in the text, and that
  /// at both ends: a lone comma stands in the middle of its field.
  RRect _placeField(MarkedPiece piece, Rect line) {
    final letters = lettersOfLine(line, fontSize);
    var beside = 0.2 * fontSize;
    if (_reachesLetter(line.left - beside, piece, line) ||
        _reachesLetter(line.right + beside, piece, line)) {
      beside = 0.1 * fontSize;
    }
    final above = 0.08 * fontSize;
    return RRect.fromLTRBR(
      letters.left - beside,
      letters.top - above,
      letters.right + beside,
      letters.bottom + above,
      Radius.circular(0.35 * fontSize),
    );
  }

  /// One stroke for every line on which a removed piece stands.
  List<_Stroke> _placeStrokes() {
    final isRtl = _paragraph.textDirection == TextDirection.rtl;
    final strokes = <_Stroke>[];
    for (final piece in text.pieces) {
      if (piece.kind != MarkedKind.removed) continue;
      for (final line in _wordsOf(piece)) {
        double besideAt(double end) =>
            _reachesLetter(end, piece, line) ? -_strokeInside : _strokeBeside;
        final Rect(:top, :bottom) = lettersOfLine(line, fontSize);
        final left = line.left - besideAt(line.left - _strokeBeside);
        final right = line.right + besideAt(line.right + _strokeBeside);
        strokes.add((
          path: penStrike(
            Rect.fromLTRB(left, top, right, bottom),
            piece.text,
            seed: strokes.length.toDouble(),
          ),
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
          Rect.fromLTRB(line.left, topOfLine(line), line.right, line.bottom),
        );
      }
    }

    for (final (:kind, :start, text: word) in text.pieces) {
      if (kind != MarkedKind.removed && kind != MarkedKind.gap) continue;
      selectTo(math.min(start, selected.end));
      from = math.max(from, start + word.length);
    }
    selectTo(selected.end);
    return places;
  }

  /// Whether a mark around a [line] of [piece] would lie on a letter beside it
  /// if it went as far as [end].
  bool _reachesLetter(double end, MarkedPiece piece, Rect line) {
    final TextPosition(:offset, :affinity) = _paragraph.getPositionForOffset(
      Offset(end, line.center.dy),
    );
    final index = affinity == TextAffinity.upstream ? offset - 1 : offset;
    // Where the line is over, the nearest letter is one of the piece itself.
    if (index >= piece.start && index < piece.start + piece.text.length) {
      return false;
    }
    final letters = _letters ??= _paragraph.text.toPlainText();
    return index >= 0 &&
        index < letters.length &&
        _letter.hasMatch(letters[index]);
  }

  /// The [_linesOf] a piece as far as its words go. The spaces at which a line
  /// ends stand there too, but nobody sees them.
  List<Rect> _wordsOf(MarkedPiece piece) {
    final (kind: _, :start, :text) = piece;
    final words = [
      for (final word in _word.allMatches(text))
        ..._linesOf(start + word.start, start + word.end),
    ];
    return [
      for (final line in _linesOf(start, start + text.length))
        ?words
            .where((word) => word.top == line.top && word.overlaps(line))
            .fold(null, _around),
    ];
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
}

int _inReadingOrder(Rect a, Rect b) =>
    a.top == b.top ? a.left.compareTo(b.left) : a.top.compareTo(b.top);

Rect _around(Rect? all, Rect next) => all?.expandToInclude(next) ?? next;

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

/// How far a stroke goes beyond the word at both ends.
const double _strokeBeside = 1.5;

/// How far inside the word it ends where another letter follows at once.
const double _strokeInside = 0.5;

final _word = RegExp(r'\S+');
final _letter = RegExp(r'[^\s\p{P}]', unicode: true);
