import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_header.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/out_of_reach.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

/// The window during the first run: a picture at the left, the words of the
/// step at the right, and all of it in the colour of the step.
class OnboardingLayout extends StatelessWidget {
  /// Creates the window of a [step].
  const OnboardingLayout({
    required this.step,
    required this.picture,
    required this.page,
    super.key,
  });

  /// The step.
  final OnboardingStep step;

  /// The picture. It stays when another step comes.
  final Widget picture;

  /// The words and buttons of the step. They take the place of those before.
  final Widget page;

  @override
  Widget build(BuildContext context) => OnboardingLook(
    child: _Window(step: step, picture: picture, page: page),
  );
}

class _Window extends StatelessWidget {
  const _Window({
    required this.step,
    required this.picture,
    required this.page,
  });

  final OnboardingStep step;
  final Widget picture;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    final measures = OnboardingMeasures.of(context);
    final margins = measures.margins;
    const overhang = OnboardingMeasures.overhang;
    return Scaffold(
      key: const Key('onboarding-screen'),
      body: Stack(
        fit: StackFit.expand,
        children: [
          _Ground(step: step),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: measures.pictureWidth,
            // Beside the picture there are controls everywhere.
            child: AppToastTarget(
              placement: AppToastPlacement.below,
              child: WindowDragArea(child: picture),
            ),
          ),
          Positioned.fill(
            left: measures.pictureWidth,
            bottom: margins.bottom,
            child: Column(
              children: [
                WindowDragArea(
                  child: Padding(
                    padding: margins.copyWith(bottom: 0),
                    child: OnboardingHeader(step: step),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: margins.left - overhang,
                      right: margins.right - overhang,
                    ),
                    child: _Pages(step: step, page: page),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Ground extends StatelessWidget {
  const _Ground({required this.step});

  final OnboardingStep step;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: step.hueIn(palette).field),
      duration: AppMotion.of(context, onboardingRecolor),
      curve: Curves.ease,
      builder: (context, color, _) => ColoredBox(color: color!),
    );
  }
}

/// The page of the last step fades out before the next one comes.
class _Pages extends StatelessWidget {
  const _Pages({required this.step, required this.page});

  final OnboardingStep step;
  final Widget page;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, const Duration(milliseconds: 300)),
      reverseDuration: AppMotion.of(context, const Duration(milliseconds: 120)),
      switchInCurve: const Interval(1 / 3, 1, curve: Curves.ease),
      switchOutCurve: Curves.ease.flipped,
      transitionBuilder: AppMotion.fadeOver,
      layoutBuilder: (current, previous) => Stack(
        fit: StackFit.expand,
        children: [
          for (final child in [...previous, ?current])
            // Nobody can use a page any more while it leaves.
            OutOfReach(
              key: child.key,
              isOut: child != current,
              child: child,
            ),
        ],
      ),
      child: AppHueScope(
        key: ValueKey(step),
        hue: step.hueIn(AppPalette.of(context)),
        ground: AppGround.tint,
        child: page,
      ),
    );
  }
}
