import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';

/// A number that slides to every new target from where it is.
///
/// A layout that hangs on a few of these moves as one piece, and only its
/// sizes are worked out anew on every frame.
class SlidingValue extends ChangeNotifier implements ValueListenable<double> {
  /// Stands at [value].
  SlidingValue(
    double value, {
    required TickerProvider vsync,
    this.duration = AppMotion.move,
    this.curve = AppMotion.curve,
  }) : _from = value,
       _target = value,
       _controller = AnimationController(vsync: vsync, value: 1) {
    _controller.addListener(notifyListeners);
  }

  /// How long it moves.
  final Duration duration;

  /// How it moves.
  final Curve curve;

  final AnimationController _controller;
  double _from;
  double _target;

  /// Part of the time in which it still stands where it was.
  double _pause = 0;

  /// Where it goes.
  double get target => _target;

  @override
  double get value {
    final moved = Interval(_pause, 1, curve: curve);
    return _from + (_target - _from) * moved.transform(_controller.value);
  }

  /// Goes to [target], after a pause of [delay], in [duration] or in the usual
  /// time. With [isInstant] it is there at once, for people who want less
  /// motion.
  void slideTo(
    double target, {
    Duration delay = Duration.zero,
    Duration? duration,
    bool isInstant = false,
  }) {
    if (target == _target) return;
    _from = value;
    _target = target;
    final whole = delay + (duration ?? this.duration);
    if (isInstant || whole == Duration.zero) {
      _controller.value = 1;
      return;
    }
    _pause = delay.inMicroseconds / whole.inMicroseconds;
    _controller.duration = whole;
    unawaited(_controller.forward(from: 0));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
