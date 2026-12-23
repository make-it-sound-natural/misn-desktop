import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lays out [child] a little wider than its place, so that it reaches over
/// both sides.
///
/// For the rows of a list: their words stand in line with the page then, and
/// not the edges of the fields around them. An [AppOverhangArea] around the
/// page makes the parts beside the column work.
class AppOverhang extends StatelessWidget {
  /// Creates a child that reaches over the sides of its place.
  const AppOverhang({required this.child, super.key});

  /// The wide child.
  final Widget child;

  /// How far it reaches over each side.
  static const double reach = 12;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth + 2 * reach;
        return OverflowBox(
          minWidth: width,
          maxWidth: width,
          fit: OverflowBoxFit.deferToChild,
          child: child,
        );
      },
    );
  }
}

/// Lets everything in [child] that reaches over its sides take the pointer
/// there.
///
/// Flutter looks for a target only inside of a box. So the outer edge of a
/// wide row, and of the button at its end, would do nothing.
class AppOverhangArea extends SingleChildRenderObjectWidget {
  /// Creates an area whose content may reach over its sides.
  const AppOverhangArea({required Widget super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderOverhangArea();
}

class _RenderOverhangArea extends RenderProxyBox {
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    final edge = Offset(
      clampDouble(position.dx, 0, size.width - precisionErrorTolerance),
      position.dy,
    );
    final beside = position - edge;
    if (beside == Offset.zero) return super.hitTest(result, position: position);
    // What is there at the edge may go on as far as the pointer, or end.
    final atEdge = BoxHitTestResult();
    super.hitTest(atEdge, position: edge);
    final isReached = atEdge.path.any(
      (entry) =>
          entry is BoxHitTestEntry &&
          entry.target.size.contains(entry.localPosition + beside),
    );
    return isReached &&
        result.addWithPaintOffset(
          offset: beside,
          position: position,
          hitTest: (result, edge) => super.hitTest(result, position: edge),
        );
  }
}
