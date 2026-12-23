import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';

/// The picture of the third step: ripples around the text cursor. Every kind
/// of context that is sent along reaches one of them.
class OnboardingRipples extends StatelessWidget {
  /// Creates the ripples.
  const OnboardingRipples({
    required this.isShown,
    required this.reach,
    required this.color,
    super.key,
  });

  /// Whether this is their step.
  final bool isShown;

  /// How many of them are reached, from the inside.
  final int reach;

  /// Colour of those that are reached. The others are pale.
  final Color color;

  static const List<double> _radii = [147, 206, 265, 324];
  static const double _stroke = 25;
  static const Offset _center = Offset(250, 360);

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (final (i, radius) in _radii.indexed)
          Positioned.fromRect(
            rect: Rect.fromCircle(
              center: _center,
              radius: radius + _stroke / 2,
            ),
            child: _Ripple(
              isShown: isShown,
              wait: 180 + 60 * i,
              color: i < reach ? color : color.withValues(alpha: 0.16),
            ),
          ),
      ],
    );
  }
}

class _Ripple extends StatelessWidget {
  const _Ripple({
    required this.isShown,
    required this.wait,
    required this.color,
  });

  final bool isShown;
  final int wait;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fade = isShown
        ? OnboardingMove(240, wait: wait)
        : const OnboardingMove(140);
    // Going, it keeps its size until nobody sees it any more.
    final growth = isShown
        ? OnboardingMove(400, wait: wait, curve: AppMotion.curve)
        : const OnboardingMove(140, curve: Threshold(1));
    return AnimatedOpacity(
      opacity: isShown ? 1 : 0,
      duration: fade.durationIn(context),
      curve: fade.curve,
      child: AnimatedScale(
        scale: isShown ? 1 : 0.7,
        duration: growth.durationIn(context),
        curve: growth.curve,
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.move),
          curve: Curves.ease,
          decoration: ShapeDecoration(
            shape: CircleBorder(
              side: BorderSide(
                color: color,
                width: OnboardingRipples._stroke,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The text cursor of the third step.
class OnboardingCaret extends StatelessWidget {
  /// Creates the cursor.
  const OnboardingCaret({
    required this.isShown,
    required this.color,
    super.key,
  });

  /// Whether this is its step.
  final bool isShown;

  /// Its colour.
  final Color color;

  @override
  Widget build(BuildContext context) {
    final fade = isShown
        ? const OnboardingMove(200, wait: 300)
        : const OnboardingMove(140);
    return AnimatedOpacity(
      opacity: isShown ? 1 : 0,
      duration: fade.durationIn(context),
      curve: fade.curve,
      child: CustomPaint(size: Size.infinite, painter: _CaretPainter(color)),
    );
  }
}

class _CaretPainter extends CustomPainter {
  _CaretPainter(this.color);

  final Color color;

  static final Path _path = Path()
    ..moveTo(250, 324)
    ..lineTo(250, 396)
    ..moveTo(230, 314)
    ..quadraticBezierTo(250, 314, 250, 328)
    ..quadraticBezierTo(250, 314, 270, 314)
    ..moveTo(230, 406)
    ..quadraticBezierTo(250, 406, 250, 392)
    ..quadraticBezierTo(250, 406, 270, 406);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    _path,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color,
  );

  @override
  bool shouldRepaint(_CaretPainter oldDelegate) => oldDelegate.color != color;
}
