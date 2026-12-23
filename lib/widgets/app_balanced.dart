import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Breaks the text in it into lines that are about equally long.
///
/// A sentence that stands on its own, such as a title, looks unfinished when
/// its last line is one short word.
class AppBalanced extends SingleChildRenderObjectWidget {
  /// Balances the lines of [child], a text.
  const AppBalanced({
    required Widget super.child,
    super.key,
    this.alignment = AlignmentDirectional.topStart,
  });

  /// Where the lines stand in the free room.
  final AlignmentGeometry alignment;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBalanced(
    alignment: alignment,
    textDirection: Directionality.maybeOf(context),
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderBalanced)
      ..alignment = alignment
      ..textDirection = Directionality.maybeOf(context);
  }
}

/// Gives the text the narrowest room in which it needs no further line.
class _RenderBalanced extends RenderAligningShiftedBox {
  _RenderBalanced({required super.alignment, required super.textDirection});

  /// Lays the text out until its room fits. Returns the size that it has when
  /// it may take all of the width, because the box around it keeps this size.
  Size _balance(
    BoxConstraints constraints,
    Size Function(BoxConstraints constraints) layOut,
  ) {
    final room = constraints.loosen();
    final widest = layOut(room);
    var tooNarrow = 0.0;
    var width = widest.width;
    while (width - tooNarrow > 1) {
      final middle = (width + tooNarrow) / 2;
      if (layOut(room.copyWith(maxWidth: middle)).height > widest.height) {
        tooNarrow = middle;
      } else {
        width = middle;
      }
    }
    layOut(room.copyWith(maxWidth: width));
    return constraints.constrain(widest);
  }

  @override
  void performLayout() {
    final child = this.child;
    if (child == null) {
      size = constraints.smallest;
      return;
    }
    size = _balance(constraints, (constraints) {
      child.layout(constraints, parentUsesSize: true);
      return child.size;
    });
    alignChild();
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child;
    if (child == null) return constraints.smallest;
    return constraints.constrain(child.getDryLayout(constraints.loosen()));
  }
}
