import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';

/// Fades its child in once, when it comes.
class Appear extends StatelessWidget {
  /// Shows [child] after [delay].
  const Appear({
    required this.child,
    super.key,
    this.duration = const Duration(milliseconds: 200),
    this.delay = Duration.zero,
    this.curve = Curves.ease,
    this.rise = 0,
  });

  /// What comes.
  final Widget child;

  /// How long it takes.
  final Duration duration;

  /// How long nothing is to be seen before that.
  final Duration delay;

  /// How it comes to rest.
  final Curve curve;

  /// From how far below it slides to its place.
  final double rise;

  @override
  Widget build(BuildContext context) {
    final total = delay + duration;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: AppMotion.of(context, total),
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: curve,
      ),
      builder: (context, share, child) => Opacity(
        opacity: share,
        child: Transform.translate(
          offset: Offset(0, rise * (1 - share)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}
