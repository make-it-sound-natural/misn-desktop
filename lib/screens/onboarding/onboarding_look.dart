import 'dart:math' as math;
import 'dart:ui' show clampDouble;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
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

  /// The measures of the first run around [context].
  factory OnboardingMeasures.of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_OnboardingMeasuresScope>()!
      .measures;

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

  /// How much larger ordinary text and the controls are than in the rest of
  /// the app. A step has few words, and in small letters they look lost.
  static const double _growth = 10 / 9;

  /// Size of the first paragraph of a step.
  double get leadSize => 17 * scale;

  /// [leadSize] in a low window.
  double get lowLeadSize => 15 * scale;

  /// Size of a title.
  double get titleSize => [36 * scale, 42.0, 0.034 * window.width].reduce(
    math.min,
  );

  /// Size of a title in a low window.
  double get lowTitleSize => math.min(26 * scale, 32);

  /// Room beside the words of the main button.
  double get mainButtonPadding => clampDouble(0.025 * window.width - 7, 17, 22);
}

/// The larger letters of the first run, and its [OnboardingMeasures].
///
/// Below it every text role and every control is larger, so
/// [AppTextStyles.scaleOf] is not the chosen menu font there.
class OnboardingLook extends StatelessWidget {
  /// Creates the look for everything in [child].
  const OnboardingLook({required this.child, super.key});

  /// The window during the first run.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scale = AppTextStyles.scaleOf(context);
    return _OnboardingMeasuresScope(
      measures: OnboardingMeasures(
        window: MediaQuery.sizeOf(context),
        scale: scale,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          textTheme: AppTextStyles.themeFor(
            AppPalette.of(context),
            scale * OnboardingMeasures._growth,
          ),
        ),
        child: child,
      ),
    );
  }
}

class _OnboardingMeasuresScope extends InheritedWidget {
  const _OnboardingMeasuresScope({
    required this.measures,
    required super.child,
  });

  final OnboardingMeasures measures;

  @override
  bool updateShouldNotify(_OnboardingMeasuresScope oldWidget) =>
      oldWidget.measures.window != measures.window ||
      oldWidget.measures.scale != measures.scale;
}
