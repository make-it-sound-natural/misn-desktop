import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lets a key that is held down press a button only once.
///
/// macOS repeats such a key. A long Enter would press the button again and
/// again, or answer a question that its first press has opened, before anybody
/// has read it. In a text field the key goes on as usual.
class AppSinglePress extends StatelessWidget {
  /// Watches over the keyboard in [child].
  const AppSinglePress({required this.child, super.key});

  /// Everything that the keyboard can reach.
  final Widget child;

  static final Set<LogicalKeyboardKey> _pressing = {
    LogicalKeyboardKey.enter,
    LogicalKeyboardKey.numpadEnter,
    LogicalKeyboardKey.space,
  };

  static bool get _isInField {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused?.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  static KeyEventResult _onKey(FocusNode _, KeyEvent event) =>
      event is KeyRepeatEvent &&
          _pressing.contains(event.logicalKey) &&
          !_isInField
      ? KeyEventResult.handled
      : KeyEventResult.ignored;

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: child,
  );
}
