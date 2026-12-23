import 'dart:math' as math;
import 'dart:ui' show clampDouble;

import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// The colour of a step.
extension OnboardingStepLook on OnboardingStep {
  /// The step takes the hue of one of the four styles.
  AppHue hueIn(AppPalette palette) => switch (this) {
    OnboardingStep.provider => palette.blue,
    OnboardingStep.accessibility => palette.orange,
    OnboardingStep.screenshotContext => palette.purple,
    OnboardingStep.done => palette.green,
  };
}

/// How long the page takes to go over to the colour of the next step.
const Duration onboardingRecolor = Duration(milliseconds: 400);

/// The measures of the first run in a window of a certain size.
///
/// The picture stands at the left, the words at the right. In a small window
/// the picture gives way sooner, so that the words keep enough room.
@immutable
class OnboardingMeasures {
  /// Creates the measures for a [window] and the chosen menu font, see
  /// [AppTextStyles.scaleOf].
  const OnboardingMeasures({required this.window, required this.scale});

  /// The measures for the window around [context].
  factory OnboardingMeasures.of(BuildContext context) => OnboardingMeasures(
    window: MediaQuery.sizeOf(context),
    scale: AppTextStyles.scaleOf(context),
  );

  /// Size of the window.
  final Size window;

  /// The chosen menu font size compared with the default one.
  final double scale;

  /// Room around the words of a page in which the focus ring of a control or
  /// the fill of a quiet button may stand out. The side margins include it.
  static const double overhang = 16;

  /// Width of the picture.
  double get pictureWidth => math.max(
    0,
    math.min(0.52 * window.width, 0.84 * window.width - 378),
  );

  /// Room between the words, the picture, and the edges of the window.
  EdgeInsets get margins => EdgeInsets.fromLTRB(
    clampDouble(0.04 * window.width - 24, overhang, 24),
    clampDouble(0.067 * window.height - 28, 12, 20),
    clampDouble(0.1 * window.width - 70, 28, 48),
    clampDouble(0.134 * window.height - 56, 24, 40),
  );

  /// Whether a step with many words has to save room.
  bool get isLow => window.height <= 210 + 594 * scale;

  /// Space between the header and the words, when there is enough of it.
  double get space => 0.084 * window.height;

  /// [space] in a low window. It does not depend on the words, so they stay
  /// where they are when another line comes.
  double get lowSpace => math.max(
    2,
    math.min(space, 0.48 * window.height - 286),
  );

  /// Size of a title.
  double get titleSize => [36 * scale, 42.0, 0.034 * window.width].reduce(
    math.min,
  );

  /// Size of a title in a low window.
  double get lowTitleSize => math.min(26 * scale, 32);

  /// Room beside the words of the main button.
  double get mainButtonPadding => clampDouble(0.025 * window.width - 7, 17, 22);
}

/// A movement in the picture. It may wait first: the parts of the picture
/// come one after another.
@immutable
class OnboardingMove {
  /// Takes [time] milliseconds after a pause of [wait] milliseconds.
  const OnboardingMove(
    this.time, {
    this.wait = 0,
    Curve curve = Curves.ease,
  }) : _curve = curve;

  /// How long it moves, in milliseconds.
  final int time;

  /// How long it stands still before that, in milliseconds.
  final int wait;

  final Curve _curve;

  /// The pause and the movement together, or no time at all when macOS asks
  /// for less motion.
  Duration durationIn(BuildContext context) =>
      AppMotion.of(context, Duration(milliseconds: wait + time));

  /// How far it is after a share of the whole duration.
  Curve get curve =>
      wait == 0 ? _curve : Interval(wait / (wait + time), 1, curve: _curve);
}
