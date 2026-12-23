import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lets the panel of a dialog grow, or shrink, from another size to its own.
///
/// The content has its final size all the time, so no text breaks anew on the
/// way. It hangs at the upper edge, and what does not fit yet is cut off.
class AppDialogGrowth extends SingleChildRenderObjectWidget {
  /// Creates a panel that has covered [share] of the way to its size.
  const AppDialogGrowth({
    required this.from,
    required this.share,
    required this.radius,
    required Widget super.child,
    super.key,
  });

  /// The size it starts with, or null when it has its own size right away.
  final Size? from;

  /// How far it has come, from 0 to 1.
  final double share;

  /// Radius of the corners at which the content is cut off.
  final double radius;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrowth(from: from, share: share, radius: radius);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderGrowth).update(
      from: from,
      share: share,
      radius: radius,
    );
  }
}

class _RenderGrowth extends RenderShiftedBox {
  _RenderGrowth({
    required Size? from,
    required double share,
    required double radius,
  }) : _from = from,
       _share = share,
       _radius = radius,
       super(null);

  Size? _from;
  double _share;
  double _radius;

  void update({
    required Size? from,
    required double share,
    required double radius,
  }) {
    if (from == _from && share == _share && radius == _radius) return;
    _from = from;
    _share = share;
    _radius = radius;
    markNeedsLayout();
  }

  final LayerHandle<ClipRRectLayer> _clip = LayerHandle();

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  Size _sizeFor(Size content, BoxConstraints constraints) {
    // Whole points keep the edges of the panel sharp.
    final full = Size(content.width, content.height.ceilToDouble());
    return constraints.constrain(Size.lerp(_from ?? full, full, _share)!);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _sizeFor(child!.getDryLayout(constraints), constraints);

  @override
  void performLayout() {
    final child = this.child!..layout(constraints, parentUsesSize: true);
    size = _sizeFor(child.size, constraints);
    (child.parentData! as BoxParentData).offset = Offset(
      (size.width - child.size.width) / 2,
      0,
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_from == null || _share == 1) {
      _clip.layer = null;
      super.paint(context, offset);
      return;
    }
    final bounds = Offset.zero & size;
    _clip.layer = context.pushClipRRect(
      needsCompositing,
      offset,
      bounds,
      RRect.fromRectAndRadius(bounds, Radius.circular(_radius)),
      super.paint,
      oldLayer: _clip.layer,
    );
  }
}
