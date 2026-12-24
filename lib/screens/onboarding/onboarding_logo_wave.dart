import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/widgets/logo_wave.dart';
import 'package:make_it_sound_natural/widgets/settling_motion.dart';

/// The wave in the ring of the logo, as the first step shows it: it stands
/// high and flows, but its ends stay put, like those of a string.
///
/// It is drawn around zero, for a ring with a radius of 28.
class OnboardingLogoWave extends ChangeNotifier {
  /// Flows from the start when [isShown].
  OnboardingLogoWave({required bool isShown}) {
    _setShape(isShown: isShown);
  }

  static const double _shownHeight = 1.32;
  static const double _shownFlow = slowLogoFlow;

  /// So many that no corner is seen in a line that is this large.
  static const int _points = 400;

  late double _height;

  /// How much its shape is that of a flowing wave.
  late double _flow;

  /// How fast it flows, 1 is full speed.
  double _pace = 1;

  /// How far it has flown, in periods.
  double _phase = 0;
  double _clock = 0;

  void _setShape({required bool isShown}) {
    _height = isShown ? _shownHeight : 1;
    _flow = isShown ? _shownFlow : 0;
  }

  /// Stands still at once.
  void settle({required bool isShown}) {
    _setShape(isShown: isShown);
    _pace = 0;
    _phase = 0;
    notifyListeners();
  }

  /// Moves on by [seconds]. When it is not [isShown] any more, it sinks back
  /// into the wave of the logo. Returns false once it stands still.
  bool advance(
    double seconds, {
    required bool isShown,
    required bool isFlowing,
  }) {
    _height = approach(_height, isShown ? _shownHeight : 1, seconds, 0.09);
    _flow = approach(_flow, isShown ? _shownFlow : 0, seconds, 0.12);
    _pace = approach(_pace, isFlowing ? 1 : 0, seconds, 0.14);
    _clock += seconds;
    _phase += _flow * _pace * seconds;
    if (!isShown) {
      // The wave of the logo begins with a whole period. It runs on to the next
      // one, never back.
      _phase = approach(_phase, (_phase + 0.3).roundToDouble(), seconds, 0.16);
    }
    notifyListeners();
    return !isSettled(isShown: isShown, isFlowing: isFlowing);
  }

  /// Whether there is nothing left to move.
  bool isSettled({required bool isShown, required bool isFlowing}) =>
      !isFlowing &&
      _pace == 0 &&
      _height == (isShown ? _shownHeight : 1) &&
      _flow == (isShown ? _shownFlow : 0) &&
      (isShown || _phase % 1 == 0);

  /// The line as it is right now.
  Path get path => Path()
    ..addPolygon(
      logoWave(
        height: _height,
        flow: _flow,
        phase: _phase,
        seconds: _clock,
        pace: _pace,
        count: _points,
      ),
      false,
    );
}
