import 'package:flutter/material.dart';

/// Lets a button keep the focus of the keyboard when it goes off.
///
/// Otherwise the focus would jump to another control, and the next key would
/// press that one.
class KeepsFocusWhileOff extends StatefulWidget {
  /// Creates it around the button [child].
  const KeepsFocusWhileOff({required this.child, super.key});

  /// The button.
  final Widget child;

  @override
  State<KeepsFocusWhileOff> createState() => _KeepsFocusWhileOffState();
}

class _KeepsFocusWhileOffState extends State<KeepsFocusWhileOff> {
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (hasFocus) => setState(() => _hasFocus = hasFocus),
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(
          // In this mode a button may have the focus while it is off.
          navigationMode: _hasFocus ? NavigationMode.directional : null,
        ),
        child: widget.child,
      ),
    );
  }
}
