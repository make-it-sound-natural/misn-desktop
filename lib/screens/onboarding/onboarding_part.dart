import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/delayed_share.dart';

/// How a part of the picture comes: a pause and the time that it takes then,
/// both in milliseconds.
typedef OnboardingArrival = ({int pause, int time, Curve curve});

/// A part of the picture that belongs to one step.
///
/// The parts come one after another. When the step is over, all of them fade
/// at once where they are.
class OnboardingPart extends StatelessWidget {
  /// Fades [child] in as [fade] says.
  const OnboardingPart({
    required this.isShown,
    required this.fade,
    required this.child,
    super.key,
  }) : move = null,
       place = _stay;

  /// Fades [child] in while it moves to its place.
  const OnboardingPart.moving({
    required this.isShown,
    required this.fade,
    required OnboardingArrival this.move,
    required this.place,
    required this.child,
    super.key,
  });

  /// Whether its step is there.
  final bool isShown;

  /// How it fades in.
  final OnboardingArrival fade;

  /// How it moves.
  final OnboardingArrival? move;

  /// Shows it on its way: it is in its place with a share of 1.
  final ValueWidgetBuilder<double> place;

  /// The part.
  final Widget child;

  static const int _farewell = 140;

  static Widget _stay(BuildContext _, double _, Widget? child) => child!;

  static Widget _fade(BuildContext _, double share, Widget? child) =>
      Opacity(opacity: share, child: child);

  @override
  Widget build(BuildContext context) {
    Duration inTime(int milliseconds) =>
        AppMotion.of(context, Duration(milliseconds: milliseconds));
    return DelayedShare(
      isOn: isShown,
      delay: inTime(isShown ? fade.pause : 0),
      duration: inTime(isShown ? fade.time : _farewell),
      curve: fade.curve,
      builder: _fade,
      child: switch (move) {
        null => child,
        // Going, it stays in its place until nobody sees it any more.
        final move => DelayedShare(
          isOn: isShown,
          delay: inTime(isShown ? move.pause : _farewell),
          duration: inTime(isShown ? move.time : 0),
          curve: move.curve,
          builder: place,
          child: child,
        ),
      },
    );
  }
}
