import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Words with a control at their end, or below them when both do not fit.
///
/// Only the layout knows how wide a control is, so no `LayoutBuilder` could
/// decide this. The words take the width that the other parts leave, but never
/// less than [minWordsWidth]: what does not fit then starts a new line.
class AppWrappingRow extends MultiChildRenderObjectWidget {
  /// Creates a row of [words] and [trailing] parts.
  AppWrappingRow({
    required Widget words,
    required this.minWordsWidth,
    required this.spacing,
    required this.runSpacing,
    super.key,
    Widget? leading,
    this.leadingGap = 0,
    List<Widget> trailing = const [],
    this.trailingWidth,
    this.isWide = false,
    Widget? longestWords,
  }) : hasLeading = leading != null,
       hasLongestWords = longestWords != null,
       super(children: [?leading, words, ...trailing, ?longestWords]);

  /// Whether a part stands before the words.
  final bool hasLeading;

  /// Whether the last child only says how much room the words can need later.
  ///
  /// The row keeps this room free below the words. The other parts do not
  /// count it: they stand in the middle of the words that are there.
  final bool hasLongestWords;

  /// Space between the part before the words and the words.
  final double leadingGap;

  /// The words get at least this width, as long as the row has it.
  final double minWordsWidth;

  /// Space between two parts beside each other.
  final double spacing;

  /// Space between two lines.
  final double runSpacing;

  /// Width of a trailing part beside the words. Below them it is as wide as
  /// the row. Null leaves every part its own width.
  final double? trailingWidth;

  /// Whether every trailing part stands on a line of its own and fills it.
  final bool isWide;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWrappingRow(this, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderWrappingRow).update(
        this,
        Directionality.of(context),
      );

  bool _hasMeasuresOf(AppWrappingRow other) =>
      other.hasLeading == hasLeading &&
      other.hasLongestWords == hasLongestWords &&
      other.leadingGap == leadingGap &&
      other.minWordsWidth == minWordsWidth &&
      other.spacing == spacing &&
      other.runSpacing == runSpacing &&
      other.trailingWidth == trailingWidth &&
      other.isWide == isWide;
}

class _PartData extends ContainerBoxParentData<RenderBox> {}

/// Parts beside each other. Each knows how far it is from the start.
class _Line {
  final List<({RenderBox part, double start, Size size})> parts = [];
  double width = 0;

  /// Height of the highest part. All parts stand in the middle of it.
  double height = 0;

  /// Free room below that.
  double free = 0;

  void add(RenderBox part, Size size, {double gap = 0}) {
    final start = parts.isEmpty ? 0.0 : width + gap;
    parts.add((part: part, start: start, size: size));
    width = start + size.width;
    height = math.max(height, size.height);
  }
}

class _RenderWrappingRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PartData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PartData> {
  _RenderWrappingRow(this._row, this._textDirection);

  AppWrappingRow _row;
  TextDirection _textDirection;

  void update(AppWrappingRow row, TextDirection textDirection) {
    final isSame = _row._hasMeasuresOf(row) && _textDirection == textDirection;
    _row = row;
    _textDirection = textDirection;
    if (!isSame) markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PartData) child.parentData = _PartData();
  }

  RenderBox? get _leading => _row.hasLeading ? firstChild : null;

  RenderBox get _words {
    final first = firstChild!;
    return _row.hasLeading ? childAfter(first)! : first;
  }

  RenderBox? get _longestWords => _row.hasLongestWords ? lastChild : null;

  Iterable<RenderBox> get _trailing => getChildrenAsList()
      .skip(_row.hasLeading ? 2 : 1)
      .where((part) => part != _longestWords);

  /// Puts the parts into lines. Every part is laid out only once.
  List<_Line> _lines(double room, ChildLayouter layOut) {
    final spacing = _row.spacing;
    final loose = BoxConstraints(maxWidth: room);
    final first = _Line();
    var before = 0.0;
    if (_leading case final leading?) {
      first.add(leading, layOut(leading, loose));
      before = first.width + _row.leadingGap;
    }

    final beside = <(RenderBox, Size)>[];
    final below = <_Line>[];
    final givenWidth = _row.isWide ? double.infinity : _row.trailingWidth;
    var free = room - before - _row.minWordsWidth;
    for (final part in _trailing) {
      var size = givenWidth == null ? layOut(part, loose) : null;
      final width = spacing + (size?.width ?? givenWidth!);
      final fits = below.isEmpty && width <= free;
      size ??= layOut(
        part,
        BoxConstraints.tightFor(width: fits ? givenWidth : room),
      );
      if (fits) {
        beside.add((part, size));
        free -= width;
      } else if (below.isNotEmpty &&
          below.last.width + spacing + size.width <= room) {
        below.last.add(part, size, gap: spacing);
      } else {
        below.add(_Line()..add(part, size));
      }
    }

    final forWords = room.isFinite
        ? BoxConstraints.tightFor(
            width: math.max<double>(0, free + _row.minWordsWidth),
          )
        : const BoxConstraints();
    final words = layOut(_words, forWords);
    first.add(_words, words, gap: _row.leadingGap);
    for (final (part, size) in beside) {
      first.add(part, size, gap: spacing);
    }
    if (_longestWords case final longest?) {
      final belowWords = (first.height - words.height) / 2;
      final more = layOut(longest, forWords).height - words.height;
      first.free = math.max(0, more - belowWords);
    }
    return [first, ...below];
  }

  Size _sizeOf(List<_Line> lines) => Size(
    lines.map((line) => line.width).reduce(math.max),
    lines.map((line) => line.height + line.free).reduce((a, b) => a + b) +
        _row.runSpacing * (lines.length - 1),
  );

  @override
  void performLayout() {
    final lines = _lines(constraints.maxWidth, ChildLayoutHelper.layoutChild);
    final content = _sizeOf(lines);
    size = constraints.constrain(content);
    var top = (size.height - content.height) / 2;
    for (final line in lines) {
      for (final (:part, :start, size: partSize) in line.parts) {
        (part.parentData! as _PartData).offset = Offset(
          _textDirection == TextDirection.ltr
              ? start
              : size.width - start - partSize.width,
          top + (line.height - partSize.height) / 2,
        );
      }
      top += line.height + line.free + _row.runSpacing;
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    _sizeOf(_lines(constraints.maxWidth, ChildLayoutHelper.dryLayoutChild)),
  );

  @override
  double computeMinIntrinsicWidth(double height) => _trailing.fold(
    _withLeading((part) => part.getMinIntrinsicWidth(double.infinity)),
    (max, part) => math.max(max, part.getMinIntrinsicWidth(double.infinity)),
  );

  @override
  double computeMaxIntrinsicWidth(double height) => _trailing.fold(
    _withLeading((part) => part.getMaxIntrinsicWidth(double.infinity)),
    (sum, part) =>
        sum +
        _row.spacing +
        (_row.trailingWidth ?? part.getMaxIntrinsicWidth(double.infinity)),
  );

  double _withLeading(double Function(RenderBox part) widthOf) {
    final words = widthOf(_words);
    final leading = _leading;
    return leading == null ? words : widthOf(leading) + _row.leadingGap + words;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
