import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/widgets/app_fold.dart';

/// An [AppFold] that never moves what the user looks at.
///
/// While it opens or closes above the part of the page that is in view, the
/// page scrolls along with it. Otherwise a click far down the page that takes
/// something away at its top would pull the clicked row from below the pointer.
class SteadyFold extends StatelessWidget {
  /// Creates a place for [child].
  const SteadyFold({required this.child, super.key});

  /// What stands here now.
  final Widget? child;

  @override
  Widget build(BuildContext context) => _ScrollsAlong(
    position: Scrollable.maybeOf(context)?.position,
    child: AppFold(child: child),
  );
}

class _ScrollsAlong extends SingleChildRenderObjectWidget {
  const _ScrollsAlong({required this.position, required Widget super.child});

  final ScrollPosition? position;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScrollsAlong(position);

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderScrollsAlong).position = position;
  }
}

class _RenderScrollsAlong extends RenderProxyBox {
  _RenderScrollsAlong(this.position);

  /// Where the page is scrolled to.
  ScrollPosition? position;

  /// Whether this box began above the view when it was last painted. Its new
  /// place is known only after the layout.
  bool get _isAboveView {
    final view = RenderAbstractViewport.maybeOf(this);
    return view != null && localToGlobal(Offset.zero, ancestor: view).dy < 0;
  }

  @override
  void performLayout() {
    final before = hasSize ? size.height : null;
    super.performLayout();
    if (before == null || before == size.height) return;
    if (_isAboveView) position?.correctBy(size.height - before);
  }
}
