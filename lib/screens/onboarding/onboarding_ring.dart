import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_logo_wave.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/settling_motion.dart';

/// Where the ring is, how large it is, by how many degrees it is turned, and
/// how thick its line is at its original size.
typedef _Place = ({
  Offset center,
  double scale,
  double angle,
  double stroke,
});

_Place _placeOf(OnboardingStep step) => switch (step) {
  OnboardingStep.provider => (
    center: const Offset(190, 436),
    scale: 11.94,
    angle: 0,
    stroke: 5.6,
  ),
  OnboardingStep.accessibility => (
    center: const Offset(300, 360),
    scale: 6.45,
    angle: 0,
    stroke: 5.6,
  ),
  OnboardingStep.screenshotContext => (
    center: const Offset(250, 360),
    scale: 3.143,
    angle: 90,
    stroke: 7.955,
  ),
  OnboardingStep.done => (
    center: const Offset(-14, 360),
    scale: 5.48,
    angle: 0,
    stroke: 5.6,
  ),
};

/// The ring of the logo. Every step has another place for it, and it travels
/// there.
///
/// Its wave belongs to the first step alone.
class OnboardingRing extends StatefulWidget {
  /// Creates the ring of a [step].
  const OnboardingRing({
    required this.step,
    required this.colors,
    required this.isFlowing,
    super.key,
  });

  /// The step.
  final OnboardingStep step;

  /// Colours of the six arcs and of the wave.
  final AppMarkColors colors;

  /// Whether the wave moves.
  final bool isFlowing;

  @override
  State<OnboardingRing> createState() => _OnboardingRingState();
}

class _OnboardingRingState extends State<OnboardingRing>
    with SingleTickerProviderStateMixin, SettlingMotion {
  static const OnboardingMove _travel = OnboardingMove(
    500,
    curve: Cubic(0.4, 0, 0.1, 1),
  );
  static const OnboardingMove _recolor = OnboardingMove(300);
  static const OnboardingMove _fade = OnboardingMove(160);

  late final OnboardingLogoWave _wave = OnboardingLogoWave(isShown: _hasWave);

  bool get _hasWave => widget.step == OnboardingStep.provider;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _follow();
  }

  @override
  void didUpdateWidget(OnboardingRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
  }

  void _follow() {
    if (AppMotion.isReduced(context)) {
      stopMotion();
      _wave.settle(isShown: _hasWave);
    } else if (!_wave.isSettled(
      isShown: _hasWave,
      isFlowing: widget.isFlowing,
    )) {
      startMotion();
    }
  }

  @override
  bool advance(double seconds) => _wave.advance(
    seconds,
    isShown: _hasWave,
    isFlowing: widget.isFlowing,
  );

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<_Place>(
      tween: _PlaceTween(_placeOf(widget.step)),
      duration: _travel.durationIn(context),
      curve: _travel.curve,
      builder: (context, place, _) => TweenAnimationBuilder<AppMarkColors>(
        tween: _ColorsTween(widget.colors),
        duration: _recolor.durationIn(context),
        curve: _recolor.curve,
        builder: (context, colors, _) => TweenAnimationBuilder<double>(
          tween: Tween(end: _hasWave ? 1 : 0),
          duration: _fade.durationIn(context),
          curve: _fade.curve,
          builder: (context, opacity, _) => CustomPaint(
            size: Size.infinite,
            painter: _RingPainter(
              place: place,
              colors: colors,
              wave: _wave,
              waveOpacity: opacity,
            ),
          ),
        ),
      ),
    );
  }
}

double _mix(double a, double b, double t) => a + (b - a) * t;

class _PlaceTween extends Tween<_Place> {
  _PlaceTween(_Place end) : super(end: end);

  @override
  _Place lerp(double t) {
    final (a, b) = (begin!, end!);
    return (
      center: Offset.lerp(a.center, b.center, t)!,
      scale: _mix(a.scale, b.scale, t),
      angle: _mix(a.angle, b.angle, t),
      stroke: _mix(a.stroke, b.stroke, t),
    );
  }
}

class _ColorsTween extends Tween<AppMarkColors> {
  _ColorsTween(AppMarkColors end) : super(end: end);

  @override
  AppMarkColors lerp(double t) {
    final (a, b) = (begin!, end!);
    return AppMarkColors(
      arcs: [
        for (final (i, arc) in a.arcs.indexed) Color.lerp(arc, b.arcs[i], t)!,
      ],
      wave: Color.lerp(a.wave, b.wave, t)!,
      tint: Color.lerp(a.tint, b.tint, t)!,
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.place,
    required this.colors,
    required this.wave,
    required this.waveOpacity,
  }) : super(repaint: wave);

  final _Place place;
  final AppMarkColors colors;
  final OnboardingLogoWave wave;
  final double waveOpacity;

  static const double _radius = 28;
  static const double _waveStroke = 5.4;

  Paint _pen(Color color, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = color;

  @override
  void paint(Canvas canvas, Size size) {
    const sixth = math.pi / 3;
    canvas
      ..save()
      ..translate(place.center.dx, place.center.dy)
      ..scale(place.scale)
      ..rotate(place.angle * math.pi / 180);
    for (final (i, color) in colors.arcs.indexed) {
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: _radius),
        i * sixth,
        sixth,
        false,
        _pen(color, place.stroke),
      );
    }
    if (waveOpacity > 0) {
      canvas.drawPath(
        wave.path,
        _pen(
          colors.wave.withValues(alpha: colors.wave.a * waveOpacity),
          _waveStroke,
        ),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.place != place ||
      oldDelegate.colors != colors ||
      oldDelegate.waveOpacity != waveOpacity;
}
