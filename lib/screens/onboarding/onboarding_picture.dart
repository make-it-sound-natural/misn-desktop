import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/onboarding_setup_state.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_look.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_ring.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_ripples.dart';
import 'package:make_it_sound_natural/screens/onboarding/onboarding_routes.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// The picture beside the words of the first run.
///
/// It is one picture for all steps: the ring of the logo travels through it,
/// and what belongs to a single step comes and goes around the ring. The words
/// say the same, so screen readers pass over it.
class OnboardingPicture extends StatefulWidget {
  /// Creates the picture of a [step].
  const OnboardingPicture({
    required this.step,
    required this.isOpen,
    required this.reach,
    super.key,
  });

  /// The step.
  final OnboardingStep step;

  /// Whether macOS has given Accessibility. Then the text gets through the
  /// ring of the second step.
  final bool isOpen;

  /// How many of the ripples of the third step are reached.
  final int reach;

  @override
  State<OnboardingPicture> createState() => _OnboardingPictureState();
}

class _OnboardingPictureState extends State<OnboardingPicture> {
  /// The size for which all parts of the picture are drawn.
  static const Size _sheet = Size(600, 720);

  /// The waves flow as long as somebody is there. After this time without a
  /// movement of the pointer they come to rest.
  static const Duration _patience = Duration(seconds: 10);

  Timer? _rest;
  bool _isAwake = true;

  /// Whether another step was there before this one.
  bool _hasTravelled = false;

  @override
  void initState() {
    super.initState();
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _wake();
  }

  @override
  void didUpdateWidget(OnboardingPicture oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.step == oldWidget.step && widget.isOpen == oldWidget.isOpen) {
      return;
    }
    _hasTravelled |= widget.step != oldWidget.step;
    _wake();
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    _rest?.cancel();
    super.dispose();
  }

  void _onPointer(PointerEvent event) {
    final wasAwake = _isAwake;
    _wake();
    if (!wasAwake) setState(() {});
  }

  void _wake() {
    _isAwake = true;
    _rest?.cancel();
    _rest = Timer(_patience, () => setState(() => _isAwake = false));
  }

  @override
  Widget build(BuildContext context) {
    final OnboardingPicture(:step, :isOpen, :reach) = widget;
    final palette = AppPalette.of(context);
    final hue = step.hueIn(palette);
    final isGate = step == OnboardingStep.accessibility;
    final isContext = step == OnboardingStep.screenshotContext;
    final blue = palette.blue;
    return ExcludeSemantics(
      child: RepaintBoundary(
        // The picture is never mirrored.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: FittedBox(
            alignment: Alignment.centerLeft,
            child: SizedBox.fromSize(
              size: _sheet,
              child: Stack(
                clipBehavior: Clip.none,
                fit: StackFit.expand,
                children: [
                  if (step == OnboardingStep.done)
                    OnboardingRoutes(isGrowing: _hasTravelled),
                  OnboardingRipples(
                    isShown: isContext,
                    reach: reach,
                    color: hue.line,
                  ),
                  OnboardingRing(
                    step: step,
                    colors: AppMarkColors(
                      arcs: switch (step) {
                        OnboardingStep.accessibility when !isOpen =>
                          List.filled(6, _closed(hue)),
                        OnboardingStep.screenshotContext => List.filled(
                          6,
                          hue.line,
                        ),
                        _ => palette.ring,
                      },
                      wave: palette.ink,
                      tint: palette.grey,
                    ),
                    isFlowing: _isAwake && step == OnboardingStep.provider,
                  ),
                  _TextWave(
                    tone: CorrectionVariantKind.casual,
                    color: palette.orange.line,
                    place: const Rect.fromLTWH(-60, 300, 330, 120),
                    from: -300,
                    isShown: isGate,
                    isFlowing: _isAwake && isGate,
                  ),
                  _TextWave(
                    tone: CorrectionVariantKind.balanced,
                    color: isOpen ? blue.line : _closed(blue),
                    place: const Rect.fromLTWH(328, 300, 254, 120),
                    from: -40,
                    isShown: isGate,
                    isFlowing: _isAwake && isGate && isOpen,
                    isFlat: !isOpen,
                  ),
                  OnboardingCaret(isShown: isContext, color: hue.line),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Colour of a part that nothing gets through.
  static Color _closed(AppHue hue) => Color.lerp(hue.field, hue.line, 0.34)!;
}

/// The picture of the second step: the text on its way into the ring, or out
/// of it.
class _TextWave extends StatelessWidget {
  const _TextWave({
    required this.tone,
    required this.color,
    required this.place,
    required this.from,
    required this.isShown,
    required this.isFlowing,
    this.isFlat = false,
  });

  final CorrectionVariantKind tone;
  final Color color;
  final Rect place;

  /// Where it comes from, seen from its [place].
  final double from;
  final bool isShown;
  final bool isFlowing;
  final bool isFlat;

  @override
  Widget build(BuildContext context) {
    final fade = isShown
        ? const OnboardingMove(200, wait: 200)
        : const OnboardingMove(140);
    // Going, it stays in its place until nobody sees it any more.
    final slide = isShown
        ? const OnboardingMove(500, wait: 150, curve: Cubic(0.2, 0.7, 0.2, 1))
        : const OnboardingMove(140, curve: Threshold(1));
    return Positioned.fromRect(
      rect: place,
      child: AnimatedOpacity(
        opacity: isShown ? 1 : 0,
        duration: fade.durationIn(context),
        curve: fade.curve,
        child: AnimatedSlide(
          offset: isShown ? Offset.zero : Offset(from / place.width, 0),
          duration: slide.durationIn(context),
          curve: slide.curve,
          child: ToneWave(
            tone: tone,
            color: color,
            pen: const (stroke: 28, period: 108),
            amplitude: isFlat ? 0 : 1,
            isRunning: isFlowing,
          ),
        ),
      ),
    );
  }
}
