import 'package:flutter/widgets.dart';

/// Tab goes through everything in here before it goes on.
///
/// The control that gets the focus is always in view. Flutter scrolls only
/// towards the side that the focus moves to, but after a turn of the wheel the
/// next control can lie beyond the other one.
class AppFocusGroup extends StatelessWidget {
  /// Keeps the controls of [child] together.
  const AppFocusGroup({required this.child, super.key});

  /// The controls. Tab takes them in the order in which one reads, or in the
  /// one that a [FocusTraversalOrder] gives them.
  final Widget child;

  /// Room above and below a control, for its ring and the faded edges.
  static const double _room = 28;

  static void _focus(
    FocusNode node, {
    ScrollPositionAlignmentPolicy? alignmentPolicy,
    double? alignment,
    Duration? duration,
    Curve? curve,
  }) {
    node.requestFocus();
    final control = node.context?.findRenderObject();
    control?.showOnScreen(
      rect: const EdgeInsets.symmetric(
        vertical: _room,
      ).inflateRect(control.paintBounds),
    );
  }

  @override
  Widget build(BuildContext context) => FocusTraversalGroup(
    policy: OrderedTraversalPolicy(
      secondary: ReadingOrderTraversalPolicy(requestFocusCallback: _focus),
      requestFocusCallback: _focus,
    ),
    child: child,
  );
}
