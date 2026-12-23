import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';

/// Makes a control paler while it is off.
///
/// A control is also off while its setting is being saved, usually for a few
/// milliseconds. So it waits a moment before it gets paler, or it would
/// flicker after every click.
class AppOffFade extends StatelessWidget {
  /// Creates the fade around [child].
  const AppOffFade({
    required this.isOff,
    required this.child,
    super.key,
    this.opacity = 0.45,
  });

  /// Whether the control can do nothing right now.
  final bool isOff;

  /// How much of the control is left to see while it is off.
  final double opacity;

  /// The control.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // It waits even when macOS asks for less motion: a flash is no better.
    final wait = AppMotion.isReduced(context)
        ? const Threshold(0.5)
        : const Interval(0.5, 1, curve: Curves.ease);
    return AnimatedOpacity(
      opacity: isOff ? opacity : 1,
      duration: isOff ? AppMotion.move : AppMotion.of(context, AppMotion.fast),
      curve: isOff ? wait : Curves.ease,
      child: child,
    );
  }
}
