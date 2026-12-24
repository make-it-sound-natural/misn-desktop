import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Knows whether the last input came from the keyboard.
///
/// Only then a focused control shows its ring. After a click the ring would
/// only repeat what the person has just done.
abstract final class InputModality {
  static bool _isKeyboard = false;
  static bool _followsPointer = false;
  static PointerDownEvent? _lastPress;

  /// Whether the last input came from the keyboard.
  static bool get isKeyboard => _isKeyboard;

  /// The last press of a mouse button, wherever it was.
  static PointerDownEvent? get lastPress => _lastPress;

  /// Starts to follow the input. Calling it again does no harm.
  static void ensureListening() {
    HardwareKeyboard.instance
      ..removeHandler(_onKey)
      ..addHandler(_onKey);
    if (_followsPointer) return;
    _followsPointer = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  /// Keys that are pressed with Command, Option or Control do not count.
  /// People who use the mouse press them too, for example to copy, or to go to
  /// another app and back.
  static bool _onKey(KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyDownEvent &&
        !keyboard.isMetaPressed &&
        !keyboard.isAltPressed &&
        !keyboard.isControlPressed) {
      _isKeyboard = true;
    }
    return false;
  }

  static void _onPointer(PointerEvent event) {
    if (event is! PointerDownEvent) return;
    _isKeyboard = false;
    _lastPress = event;
  }
}
