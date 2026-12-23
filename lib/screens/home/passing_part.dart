import 'package:flutter/widgets.dart';

/// A part of the page that can go away while one of its buttons has the focus.
///
/// The page takes the focus then. Flutter would give it to the text field that
/// had it before, and what the user types next would end up there.
class PassingPart extends StatefulWidget {
  /// Watches over the focus in [child].
  const PassingPart({required this.child, super.key, this.isShown = true});

  /// Whether the part is there for the keyboard. Without that it may stay in
  /// the tree, to fade or to keep its state.
  final bool isShown;

  /// The part.
  final Widget child;

  @override
  State<PassingPart> createState() => _PassingPartState();
}

class _PassingPartState extends State<PassingPart> {
  final _focus = FocusNode(canRequestFocus: false, skipTraversal: true);

  void _leaveFocusToPage() {
    if (_focus.hasFocus) FocusManager.instance.primaryFocus?.unfocus();
  }

  @override
  void didUpdateWidget(PassingPart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.isShown) _leaveFocusToPage();
  }

  @override
  void deactivate() {
    _leaveFocusToPage();
    super.deactivate();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    includeSemantics: false,
    descendantsAreFocusable: widget.isShown,
    child: widget.child,
  );
}
