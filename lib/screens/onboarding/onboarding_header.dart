import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// What the setup is about, and how far it is.
class OnboardingHeader extends StatelessWidget {
  /// Creates the header of a [step].
  const OnboardingHeader({required this.step, super.key});

  /// The step.
  final OnboardingStep step;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return TweenAnimationBuilder<Color?>(
      // In another theme the words change at once, like everything else.
      key: ValueKey(palette.isDark),
      tween: ColorTween(end: step.hueIn(palette).ink),
      duration: AppMotion.of(context, onboardingRecolor),
      curve: Curves.ease,
      builder: (context, ink, _) {
        final words = AppTextStyles.strongOf(context).copyWith(color: ink);
        return Row(
          spacing: 12,
          children: [
            _Progress(step: step, style: words),
            Expanded(
              child: Text(
                AppLocalizations.of(context)!.onboardingTitle,
                style: words,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Four arcs, one for each step, around the number of the current one.
class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.style});

  final OnboardingStep step;
  final TextStyle style;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    const steps = OnboardingStep.values;
    final number = step.index + 1;
    return Semantics(
      image: true,
      label: '$number / ${steps.length}',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: _size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            for (final other in steps)
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(
                  end: other
                      .hueIn(palette)
                      .line
                      .withValues(
                        alpha: other.index <= step.index ? 1 : 0.22,
                      ),
                ),
                duration: AppMotion.of(
                  context,
                  const Duration(milliseconds: 300),
                ),
                curve: Curves.ease,
                builder: (context, color, _) => CustomPaint(
                  painter: _ArcPainter(quarter: other.index, color: color!),
                ),
              ),
            Center(
              child: Text(
                '$number',
                textScaler: TextScaler.noScaling,
                style: style.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  height: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  _ArcPainter({required this.quarter, required this.color});

  /// Which quarter of the ring it is, clockwise from the top.
  final int quarter;
  final Color color;

  /// Half of the gap between two arcs, in degrees.
  static const double _gap = 14;

  @override
  void paint(Canvas canvas, Size size) {
    const degree = math.pi / 180;
    canvas.drawArc(
      Rect.fromCircle(center: size.center(Offset.zero), radius: 18),
      (quarter * 90 - 90 + _gap) * degree,
      (90 - 2 * _gap) * degree,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter oldDelegate) => oldDelegate.color != color;
}
