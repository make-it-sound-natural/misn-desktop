import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_fold_transition.dart';

/// Room for something that comes and goes, for example a warning.
///
/// When [child] appears or becomes null, what stands below it moves smoothly.
/// A child that is there from the start just stands there. Space around the
/// child belongs into it, otherwise that space comes and goes with a jump.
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
    if (shown == null) return const SizedBox.shrink();
    return AppFoldTransition(
      open: _open,
      isLeaving: widget.child == null,
      child: shown,
    );
  }
}
