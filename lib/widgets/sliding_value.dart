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
    Duration duration = AppMotion.move,
    this.curve = AppMotion.curve,
  }) : _from = value,
       _target = value,
       _controller = AnimationController(
         vsync: vsync,
         duration: duration,
         value: 1,
       ) {
    _controller.addListener(notifyListeners);
  }

  /// How it moves.
  final Curve curve;

  final AnimationController _controller;
  double _from;
  double _target;

  /// Where it goes.
  double get target => _target;

  @override
  double get value =>
      _from + (_target - _from) * curve.transform(_controller.value);

  /// Goes to [target]. With [isInstant] it is there at once, for people who
  /// want less motion.
  void slideTo(double target, {bool isInstant = false}) {
    if (target == _target) return;
    _from = value;
    _target = target;
    if (isInstant) {
      _controller.value = 1;
    } else {
      unawaited(_controller.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
