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

  /// The last message. It still fades when there is nothing to say any more.
  late String _message = widget.message ?? '';

  @override
  void didUpdateWidget(AppTip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message case final message?) {
      _message = message;
    } else if (oldWidget.message != null) {
      // One that has only just come goes at once, which is not possible while
      // the page is being built.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.message == null) Tooltip.dismissAllToolTips();
      });
    }
  }

  @override
  Widget build(BuildContext context) => TooltipVisibility(
    visible: widget.message != null,
    child: Tooltip(
      message: _message,
      // The child has a name. This would only put an empty group around it.
      excludeFromSemantics: true,
      verticalOffset: switch (widget.childHeight) {
        null => null,
        final height => height / 2 + 10,
      },
      child: KeyedSubtree(key: _child, child: widget.child),
    ),
  );
}
