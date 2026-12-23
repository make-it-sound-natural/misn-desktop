import 'package:flutter/material.dart';

/// A [Tooltip] that sometimes has nothing to say.
///
/// Without a message [Tooltip] builds its child in another place. A button
/// would lose the focus and jump to the end of its animations whenever the
/// message comes or goes, here it keeps them.
class AppTip extends StatefulWidget {
  /// Explains [child] while there is a [message].
  const AppTip({
    required this.message,
    required this.child,
    super.key,
    this.childHeight,
  });

  /// What is shown after a moment under the pointer, or null.
  final String? message;

  /// The control.
  final Widget child;

  /// Height of [child], if it is not as high as a button. The message keeps
  /// the same distance from every child.
  final double? childHeight;

  @override
  State<AppTip> createState() => _AppTipState();
}

class _AppTipState extends State<AppTip> {
  final GlobalKey _child = GlobalKey();

  @override
  Widget build(BuildContext context) => Tooltip(
    message: widget.message ?? '',
    // The child has a name. This would only put an empty group around it.
    excludeFromSemantics: true,
    verticalOffset: switch (widget.childHeight) {
      null => null,
      final height => height / 2 + 10,
    },
    child: KeyedSubtree(key: _child, child: widget.child),
  );
}
