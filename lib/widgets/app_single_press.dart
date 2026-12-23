import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Lets a key that is held down press a button only once.
///
/// macOS repeats such a key. A long Enter would press the button again and
/// again, or answer a question that its first press has opened, before anybody
/// has read it. In a text field the key goes on as usual, unless its first
/// press has opened that field.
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

  /// The text field in which the key went down, if any. The key repeats only
  /// there.
  static FocusNode? _field;

  static FocusNode? get _focusedField {
    final focused = FocusManager.instance.primaryFocus;
    final isField =
        focused?.context?.findAncestorWidgetOfExactType<EditableText>() != null;
    return isField ? focused : null;
  }

  static KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (!_pressing.contains(event.logicalKey)) return KeyEventResult.ignored;
    final focused = _focusedField;
    if (event is KeyDownEvent) _field = focused;
    return event is KeyRepeatEvent && (focused == null || focused != _field)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    includeSemantics: false,
    onKeyEvent: _onKey,
    child: child,
  );
}
