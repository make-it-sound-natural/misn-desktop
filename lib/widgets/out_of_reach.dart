import 'package:flutter/widgets.dart';

/// A part of the page that nobody can use for now, although it still has its
/// place and may still be seen: it fades out, for example.
///
/// The pointer, the keyboard, and screen readers do not find it any more. When
/// it has the focus, the control that had it before gets it back. Where that
/// must not happen, it stands in a `PassingPart`.
class OutOfReach extends StatelessWidget {
  /// Takes [child] away from everybody while it [isOut].
  const OutOfReach({required this.isOut, required this.child, super.key});

  /// Whether nobody can use the part. It keeps its state meanwhile.
  final bool isOut;

  /// The part.
  final Widget child;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: isOut,
    child: ExcludeFocus(
      excluding: isOut,
      child: ExcludeSemantics(excluding: isOut, child: child),
    ),
  );
}
