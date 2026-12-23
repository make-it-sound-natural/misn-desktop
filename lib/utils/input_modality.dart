import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';

/// Knows whether the last input came from the keyboard.
///
/// Only then a focused control shows its ring. After a click the ring would
/// only repeat what the person has just done.
abstract final class InputModality {
  static bool _isKeyboard = false;
  static bool _followsPointer = false;

  /// Whether the last input came from the keyboard.
  static bool get isKeyboard => _isKeyboard;

  /// Starts to follow the input. Calling it again does no harm.
  static void ensureListening() {
    HardwareKeyboard.instance
      ..removeHandler(_onKey)
      ..addHandler(_onKey);
    if (_followsPointer) return;
    _followsPointer = true;
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
  }

  static bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent) _isKeyboard = true;
    return false;
  }

  static void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent) _isKeyboard = false;
  }
}
