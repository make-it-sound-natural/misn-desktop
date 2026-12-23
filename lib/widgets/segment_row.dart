import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Places the choices of a segmented control and paints the fill below the
/// chosen one.
///
/// The choices stand in one row. When they do not fit, an even number of them
/// stands in two columns and an odd number in one, because lines of different
/// lengths look ragged. Two columns must not break a word.
class SegmentRow extends MultiChildRenderObjectWidget {
  /// Creates the row.
  const SegmentRow({
    required this.chosen,
    required this.slide,
    required this.color,
    required this.isExpanded,
    required super.children,
    super.key,
  });

  /// Index of the chosen one, or null when there is none.
  final int? chosen;

  /// How far the fill has come from the last choice to this one, 0 to 1.
  final Animation<double> slide;

  /// Colour of the fill.
  final Color color;

  /// Whether the choices share the whole width.
  final bool isExpanded;

  @override
  RenderSegmentRow createRenderObject(BuildContext context) =>
      RenderSegmentRow(this, Directionality.of(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSegmentRow renderObject,
  ) => renderObject.update(this, Directionality.of(context));
}

/// The place of one choice in a [RenderSegmentRow].
class SegmentParentData extends ContainerBoxParentData<RenderBox> {}

/// Lays out and paints a [SegmentRow].
class RenderSegmentRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, SegmentParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, SegmentParentData> {
  /// Creates the row without its choices.
  RenderSegmentRow(this._row, this._textDirection);

  static const Radius _corner = Radius.circular(22);

  SegmentRow _row;
  TextDirection _textDirection;

  /// Where the fill was when another choice was made. Null while it does not
  /// slide.
  Rect? _from;

  /// Where the fill was painted last.
  Rect? _painted;

  /// Takes over what [row] says.
  void update(SegmentRow row, TextDirection textDirection) {
    if (row.chosen != _row.chosen) {
      // Only from choice to choice there is something to slide.
      final slides = row.chosen != null && _row.chosen != null;
      _from = slides ? _painted : null;
    }
    if (attached && row.slide != _row.slide) {
      _row.slide.removeListener(markNeedsPaint);
      row.slide.addListener(markNeedsPaint);
    }
    if (row.isExpanded != _row.isExpanded || textDirection != _textDirection) {
      markNeedsLayout();
    }
    _row = row;
    _textDirection = textDirection;
    markNeedsPaint();
  }

  /// The place of the chosen one.
  Rect? get _chosenPlace {
    final chosen = _row.chosen;
    if (chosen == null) return null;
    final child = getChildrenAsList()[chosen];
    if (!child.hasSize) return null;
    return (child.parentData! as SegmentParentData).offset & child.size;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _row.slide.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _row.slide.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! SegmentParentData) {
      child.parentData = SegmentParentData();
    }
  }

  /// The narrowest that every choice can be.
  double get _widestWord => [
    for (final child in getChildrenAsList())
      child.getMinIntrinsicWidth(double.infinity),
  ].reduce(math.max);

  ({Size size, List<Rect> places}) _arrange(BoxConstraints constraints) {
    final children = getChildrenAsList();
    final naturals = [
      for (final child in children) child.getMaxIntrinsicWidth(double.infinity),
    ];
    final sum = naturals.fold<double>(0, (sum, width) => sum + width);
    // The room is often computed from the same numbers. The tiny error of such
    // a sum must not break the row.
    final fits = sum <= constraints.maxWidth + precisionErrorTolerance;
    final columns = switch (children.length) {
      final count when fits => count,
      final count
          when count.isEven && 2 * _widestWord <= constraints.maxWidth =>
        2,
      _ => 1,
    };
    final needed = fits ? sum : naturals.reduce(math.max) * columns;
    final width = _row.isExpanded && constraints.hasBoundedWidth
        ? constraints.maxWidth
        : constraints.constrainWidth(needed);

    final places = <Rect>[];
    var top = 0.0;
    for (var first = 0; first < children.length; first += columns) {
      final widths = [
        for (var i = first; i < first + columns; i++)
          // In one row everyone gets the same share of what is left.
          fits ? naturals[i] + (width - sum) / columns : width / columns,
      ];
      final height = [
        for (final (i, width) in widths.indexed)
          children[first + i].getMaxIntrinsicHeight(width),
      ].reduce(math.max);
      var start = 0.0;
      for (final own in widths) {
        final left = _textDirection == TextDirection.ltr
            ? start
            : width - start - own;
        places.add(Rect.fromLTWH(left, top, own, height));
        start += own;
      }
      top += height;
    }
    return (size: Size(width, top), places: places);
  }

  @override
  double computeMinIntrinsicWidth(double height) => _widestWord;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _arrange(const BoxConstraints()).size.width;

  @override
  double computeMinIntrinsicHeight(double width) =>
      _arrange(BoxConstraints(maxWidth: width)).size.height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(_arrange(constraints).size);

  @override
  void performLayout() {
    final before = _chosenPlace;
    final (size: needed, :places) = _arrange(constraints);
    size = constraints.constrain(needed);
    for (final (i, child) in getChildrenAsList().indexed) {
      child.layout(BoxConstraints.tight(places[i].size), parentUsesSize: true);
      (child.parentData! as SegmentParentData).offset = places[i].topLeft;
    }
    // When the window changes its size, the fill is at its new place at once.
    if (_chosenPlace != before) _from = _painted = null;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final place = _chosenPlace;
    if (place != null) {
      final fill = Rect.lerp(_from ?? place, place, _row.slide.value)!;
      _painted = fill;
      context.canvas.drawRRect(
        RRect.fromRectAndRadius(fill.shift(offset), _corner),
        Paint()..color = _row.color,
      );
    }
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
