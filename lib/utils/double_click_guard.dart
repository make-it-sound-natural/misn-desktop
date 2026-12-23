import 'package:flutter/gestures.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';

/// Keeps the second press of a double click away from what the first click has
/// just brought under the pointer.
///
/// Some people double-click everything. When the first click opens or closes a
/// dialog, the second one would press something they have not even seen yet.
abstract final class DoubleClickGuard {
  static PointerDownEvent? _press;
  static bool _isListening = false;

  /// To be called when something else is under the pointer from now on.
  static void screenChanges() {
    _press = InputModality.lastPress;
    if (_isListening) return;
    _isListening = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  /// Whether [event] belongs to the click that has changed the screen.
  ///
  /// Only what acts before the button is released has to ask. For everything
  /// else such a press ends before it becomes a click.
  static bool isSecondPress(PointerDownEvent event) {
    final first = _press;
    if (first == null) return false;
    final gap = event.timeStamp - first.timeStamp;
    // Nobody presses twice at the same moment, only a program does.
    return gap > Duration.zero &&
        gap < kDoubleTapTimeout &&
        (event.position - first.position).distance < kDoubleTapSlop;
  }

  static void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent || !isSecondPress(event)) return;
    GestureBinding.instance.cancelPointer(event.pointer);
    // Some people even click three times.
    _press = event;
  }
}
