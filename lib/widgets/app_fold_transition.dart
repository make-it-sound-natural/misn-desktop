import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Gives [child] a share of its height and lets it fade, so that what stands
/// below it makes room smoothly.
///
/// The child is always laid out in its full size and stays at its upper edge,
/// so its text never breaks anew. Whoever uses it moves [open].
class AppFoldTransition extends StatefulWidget {
  /// Creates a child that is as open as [open] says.
  const AppFoldTransition({
    required this.open,
    required this.isLeaving,
    required this.child,
    super.key,
    this.isClipped = true,
  });

  /// Folded away at 0, in full height at 1.
  final Animation<double> open;

  /// Whether the child is about to go. Nothing in it can be used then, and it
  /// hands the keyboard focus to the control nearest to it.
  final bool isLeaving;

  /// Whether the part that has no room yet is cut off. Otherwise it hangs over
  /// what stands below.
  final bool isClipped;

  /// What comes and goes.
  final Widget child;

  @override
  State<AppFoldTransition> createState() => _AppFoldTransitionState();
}

class _AppFoldTransitionState extends State<AppFoldTransition> {
  final FocusNode _group = FocusNode(
    debugLabel: 'AppFoldTransition',
    canRequestFocus: false,
    skipTraversal: true,
  );

  @override
  void didUpdateWidget(AppFoldTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isLeaving || oldWidget.isLeaving || !_group.hasFocus) return;
    final from = FocusManager.instance.primaryFocus!.rect.center;
    // By then everything that leaves together with this child is known.
    WidgetsBinding.instance.addPostFrameCallback((_) => _passFocusOn(from));
  }

  @override
  void dispose() {
    _group.dispose();
    super.dispose();
  }

  void _passFocusOn(Offset from) {
    if (!mounted) return;
    FocusNode? nearest;
    var shortest = double.infinity;
    for (final node in _group.nearestScope!.traversalDescendants) {
      final way = (node.rect.center - from).distance;
      // What stands below comes later in the tree. It moves up to the place
      // that gets free, so it wins when two are about as near.
      if (way > shortest + 1) continue;
      nearest = node;
      shortest = math.min(shortest, way);
    }
    nearest?.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _group,
      descendantsAreFocusable: !widget.isLeaving,
      includeSemantics: false,
      child: IgnorePointer(
        ignoring: widget.isLeaving,
        child: ExcludeSemantics(
          excluding: widget.isLeaving,
          child: AnimatedBuilder(
            animation: widget.open,
            builder: (context, child) => _Folded(
              share: widget.open.value,
              isClipped: widget.isClipped,
              child: child!,
            ),
            child: FadeTransition(opacity: widget.open, child: widget.child),
          ),
        ),
      ),
    );
  }
}

class _Folded extends SingleChildRenderObjectWidget {
  const _Folded({
    required this.share,
    required this.isClipped,
    required Widget super.child,
  });

  final double share;
  final bool isClipped;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderFolded(share: share, isClipped: isClipped);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderFolded).update(
      share: share,
      isClipped: isClipped,
    );
  }
}

class _RenderFolded extends RenderProxyBox {
  _RenderFolded({required double share, required bool isClipped})
    : _share = share,
      _isClipped = isClipped;

  double _share;
  bool _isClipped;

  void update({required double share, required bool isClipped}) {
    if (share == _share && isClipped == _isClipped) return;
    _share = share;
    _isClipped = isClipped;
    markNeedsLayout();
  }

  /// How far the ring of a focused control and a shadow may reach over the
  /// other three edges.
  static const double _overhang = 60;

  final LayerHandle<ClipRectLayer> _clip = LayerHandle();

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  BoxConstraints _inner(BoxConstraints constraints) =>
      constraints.copyWith(minHeight: 0);

  Size _sizeFor(Size full, BoxConstraints constraints) =>
      constraints.constrain(Size(full.width, full.height * _share));

  @override
  double computeMinIntrinsicHeight(double width) =>
      super.computeMinIntrinsicHeight(width) * _share;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      super.computeMaxIntrinsicHeight(width) * _share;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _sizeFor(child!.getDryLayout(_inner(constraints)), constraints);

  @override
  void performLayout() {
    final child = this.child!
      ..layout(_inner(constraints), parentUsesSize: true);
    size = _sizeFor(child.size, constraints);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_isClipped || size.height >= child!.size.height) {
      _clip.layer = null;
      super.paint(context, offset);
      return;
    }
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTRB(
        -_overhang,
        -_overhang,
        size.width + _overhang,
        size.height,
      ),
      super.paint,
      oldLayer: _clip.layer,
    );
  }
}
