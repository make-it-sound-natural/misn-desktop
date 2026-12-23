import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/services/window_service.dart';

/// Moves the window by the empty parts of [child], as a title bar does.
///
/// The window has no title bar of its own: the page reaches its top edge. Put
/// this around whatever lies there. A press beside the controls takes the
/// window along, and a double click does what macOS is set to do on a title
/// bar. Text counts as empty.
///
/// Every control inside that takes part in gestures keeps its clicks: the
/// buttons and fields of Flutter do, and so does everything with a
/// `GestureDetector`. For the same reason the window does not move when a
/// widget around this one listens for taps, or another area like this one.
///
/// A press here does not end typing in a text field elsewhere.
class WindowDragArea extends StatelessWidget {
  /// Creates an area that moves the window.
  const WindowDragArea({required this.child, super.key});

  /// What lies at the top of the page.
  final Widget child;

  /// How far the buttons of the window, with some room, reach down. They are
  /// on the left, also in languages that go from right to left.
  static const double buttonsHeight = 46;

  @override
  Widget build(BuildContext context) {
    return TapRegion(
      // The group of all text fields. A press outside of it ends typing.
      groupId: EditableText,
      behavior: HitTestBehavior.translucent,
      child: RawGestureDetector(
        behavior: HitTestBehavior.translucent,
        excludeFromSemantics: true,
        gestures: {
          _WindowDragRecognizer:
              GestureRecognizerFactoryWithHandlers<_WindowDragRecognizer>(
                _WindowDragRecognizer.new,
                (_) {},
              ),
        },
        child: child,
      ),
    );
  }
}

/// Answers a press that no control wants.
///
/// The gesture arena gives a press to its only member as soon as the press has
/// reached everybody, thus before the pointer moves or the button goes up. With
/// a control below the pointer there are two members, and this one gives way.
class _WindowDragRecognizer extends OneSequenceGestureRecognizer {
  _WindowDragRecognizer()
    : super(
        supportedDevices: const {PointerDeviceKind.mouse},
        allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
      );

  Offset _pressedAt = Offset.zero;
  bool _isAlone = false;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    _pressedAt = event.position;
    _isAlone = false;
  }

  @override
  void acceptGesture(int pointer) => _isAlone = true;

  @override
  void rejectGesture(int pointer) => stopTrackingPointer(pointer);

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerDownEvent) return;
    if (_isAlone && event is PointerMoveEvent) {
      final distance = (event.position - _pressedAt).distance;
      if (distance <= kPrecisePointerPanSlop) return;
      unawaited(WindowService.startDrag());
    } else if (_isAlone && event is PointerUpEvent) {
      unawaited(WindowService.clickTitleBar());
    }
    stopTrackingPointer(event.pointer);
  }

  @override
  void didStopTrackingLastPointer(int pointer) =>
      resolve(GestureDisposition.rejected);

  @override
  String get debugDescription => 'window drag';
}
