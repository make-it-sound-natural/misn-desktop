import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_fold_transition.dart';

/// Room for something that comes and goes, for example a warning.
///
/// When [child] appears or becomes null, what stands below it moves smoothly.
/// A child that is there from the start just stands there. Space around the
/// child belongs into it, otherwise that space comes and goes with a jump.
///
/// It never moves what the user looks at. While it opens or closes above the
/// part of a page that is in view, the page scrolls along with it. Otherwise a
/// click far down the page that takes something away at its top would pull the
/// clicked row from below the pointer.
class AppFold extends StatefulWidget {
  /// Creates a place for [child].
  const AppFold({required this.child, super.key});

  /// What stands here now.
  final Widget? child;

  @override
  State<AppFold> createState() => _AppFoldState();
}

class _AppFoldState extends State<AppFold> with SingleTickerProviderStateMixin {
  late final AnimationController _time;
  late final CurvedAnimation _open;

  /// The last child, also while it folds away.
  Widget? _shown;

  @override
  void initState() {
    super.initState();
    _shown = widget.child;
    _time = AnimationController(vsync: this, value: _shown == null ? 0 : 1);
    _open = CurvedAnimation(
      parent: _time,
      curve: AppMotion.curve,
      reverseCurve: AppMotion.curve.flipped,
    );
  }

  @override
  void didUpdateWidget(AppFold oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isOpen = widget.child != null;
    if (isOpen) _shown = widget.child;
    if (isOpen == (oldWidget.child != null)) return;
    _time.duration = AppMotion.of(context, AppMotion.fold);
    unawaited(isOpen ? _time.forward() : _time.reverse().then((_) => _clear()));
  }

  /// Without motion this comes after the frame in which the child has lost its
  /// height, so that it can still hand on the focus.
  void _clear() {
    if (mounted && _time.isDismissed) setState(() => _shown = null);
  }

  @override
  void dispose() {
    _open.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return _ScrollsAlong(
      position: Scrollable.maybeOf(context)?.position,
      child: shown == null
          ? const SizedBox.shrink()
          : AppFoldTransition(
              open: _open,
              isLeaving: widget.child == null,
              child: shown,
            ),
    );
  }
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
