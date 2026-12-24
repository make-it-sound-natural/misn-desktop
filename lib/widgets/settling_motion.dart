import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Moves [value] towards [target]; [tau] is the time in seconds in which it
/// covers two thirds of the way.
///
/// The target may change at any moment and the movement goes on from where it
/// is, so nothing ever jumps. It arrives once it is [closeEnough] to see no
/// difference.
double approach(
  double value,
  double target,
  double seconds,
  double tau, {
  double closeEnough = 0.003,
}) {
  final next = target + (value - target) * math.exp(-seconds / tau);
  return (next - target).abs() < closeEnough ? target : next;
}

/// Runs [advance] on every frame until it reports that all is settled.
///
/// Nothing ticks while the picture stands still.
mixin SettlingMotion<T extends StatefulWidget>
    on State<T>, SingleTickerProviderStateMixin<T> {
  Ticker? _ticker;
  Duration _before = Duration.zero;

  /// Moves the picture on by [seconds]. Returns false once it has settled.
  bool advance(double seconds);

  /// Starts the frames, unless they already run.
  void startMotion() {
    final ticker = _ticker ??= createTicker(_onTick);
    if (ticker.isActive) return;
    _before = Duration.zero;
    unawaited(ticker.start());
  }

  /// Stops the frames at once.
  void stopMotion() => _ticker?.stop();

  void _onTick(Duration elapsed) {
    final seconds = (elapsed - _before).inMicroseconds / 1e6;
    _before = elapsed;
    // After a pause the movement goes on, it does not catch up.
    if (!advance(math.min(seconds, _longestStep))) stopMotion();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    super.dispose();
  }
}

const double _longestStep = 0.05;
