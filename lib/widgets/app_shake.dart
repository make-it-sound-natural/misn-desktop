import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';

/// Shakes [child] shortly whenever [misses] goes up: the answer to a check
/// that has found nothing new.
class AppShake extends StatefulWidget {
  /// Creates something that can say no.
  const AppShake({required this.misses, required this.child, super.key});

  /// How often the check has failed.
  final int misses;

  /// What shakes.
  final Widget child;

  @override
  State<AppShake> createState() => _AppShakeState();
}

class _AppShakeState extends State<AppShake>
    with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 300),
  );

  static final Animatable<double> _way = TweenSequence([
    for (final (from, to) in const [
      (0.0, -4.0),
      (-4.0, 4.0),
      (4.0, -4.0),
      (-4.0, 4.0),
      (4.0, 0.0),
    ])
      TweenSequenceItem(
        tween: Tween(begin: from, end: to),
        weight: 1,
      ),
  ]);

  @override
  void didUpdateWidget(AppShake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.misses > oldWidget.misses && !AppMotion.isReduced(context)) {
      unawaited(_time.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _time,
      builder: (context, child) => Transform.translate(
        offset: Offset(_way.evaluate(_time), 0),
        child: child,
      ),
      child: widget.child,
    );
  }
}
