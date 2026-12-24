import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_off_fade.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/patience.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// The four styles to choose from, each a field in its colour with its wave.
///
/// The fields fill the whole width: four in a row, or two where the longest
/// name would not fit. The wave of a field runs under the pointer and while
/// the keyboard is on it.
class AppTonePicker extends StatelessWidget {
  /// Creates the choice. Without [onChanged] nothing can be chosen.
  const AppTonePicker({
    required this.value,
    required this.onChanged,
    super.key,
    this.semanticLabel,
  });

  /// The chosen style. The first one after null is there at once.
  final CorrectionVariantKind? value;

  /// Called with the style that somebody picks.
  final ValueChanged<CorrectionVariantKind>? onChanged;

  /// What is chosen here, for screen readers.
  final String? semanticLabel;

  static const double _gap = 8;

  /// How many fields stand in a row. [scale] is the size of the letters, see
  /// [AppTextStyles.scaleOf].
  ///
  /// The longest name, the Russian one for balanced, needs this much.
  static int _columnsIn(double width, double scale) =>
      width >= 532 * scale + 122 ? 4 : 2;

  @override
  Widget build(BuildContext context) {
    final onChanged = this.onChanged;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: semanticLabel,
      child: RadioGroup<CorrectionVariantKind>(
        groupValue: value,
        onChanged: (tone) {
          if (tone != null) onChanged?.call(tone);
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = _columnsIn(width, AppTextStyles.scaleOf(context));
            // The fields stay the same widgets when the number of columns
            // changes, so none of them loses the focus.
            return Wrap(
              spacing: _gap,
              runSpacing: _gap,
              children: [
                for (final tone in CorrectionVariantKind.values)
                  SizedBox(
                    key: ValueKey(tone),
                    width: (width - _gap * (columns - 1)) / columns,
                    child: _ToneField(
                      tone: tone,
                      isChosen: tone == value,
                      hasChoice: value != null,
                      onTap: onChanged == null ? null : () => onChanged(tone),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ToneField extends StatefulWidget {
  const _ToneField({
    required this.tone,
    required this.isChosen,
    required this.hasChoice,
    required this.onTap,
  });

  final CorrectionVariantKind tone;
  final bool isChosen;

  /// Whether this style or another one is chosen.
  final bool hasChoice;
  final VoidCallback? onTap;

  @override
  State<_ToneField> createState() => _ToneFieldState();
}

class _ToneFieldState extends State<_ToneField>
    with RadioClient<CorrectionVariantKind>, Patience {
  @override
  final FocusNode focusNode = FocusNode();

  @override
  CorrectionVariantKind get radioValue => widget.tone;

  @override
  bool get tristate => false;

  @override
  void initState() {
    super.initState();
    focusNode.addListener(_onFocusChange);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    registry = RadioGroup.maybeOf<CorrectionVariantKind>(context);
  }

  @override
  void dispose() {
    registry = null;
    focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (focusNode.hasFocus) wake();
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => wake(),
      onHover: (_) => wake(),
      child: Semantics(
        container: true,
        inMutuallyExclusiveGroup: true,
        checked: widget.isChosen,
        enabled: widget.onTap != null,
        child: AppTap(
          onTap: widget.onTap,
          focusNode: focusNode,
          radius: _ToneFieldLook.radius,
          builder: (context, state) => _ToneFieldLook(
            // A saved style that is read a little later just stands there.
            // Only a change from one style to another one moves.
            key: ValueKey(widget.hasChoice),
            tone: widget.tone,
            isChosen: widget.isChosen,
            isEnabled: widget.onTap != null,
            isHovered: state.isHovered,
            isRunning:
                isAwake &&
                (state.isHovered ||
                    (state.isFocused && InputModality.isKeyboard)),
          ),
        ),
      ),
    );
  }
}

class _ToneFieldLook extends StatelessWidget {
  const _ToneFieldLook({
    required this.tone,
    required this.isChosen,
    required this.isEnabled,
    required this.isHovered,
    required this.isRunning,
    super.key,
  });

  static const double radius = 22;

  final CorrectionVariantKind tone;
  final bool isChosen;
  final bool isEnabled;
  final bool isHovered;

  /// Whether the wave travels.
  final bool isRunning;

  @override
  Widget build(BuildContext context) {
    final hue = AppPalette.of(context).ofTone(tone);
    final duration = AppMotion.of(context, AppMotion.fast);
    return AppOffFade(
      isOff: !isEnabled,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.ease,
        // A line of words has more room below its letters than the wave has
        // above it.
        padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
        decoration: BoxDecoration(
          color: isChosen
              ? hue.solid
              : Color.lerp(hue.field, hue.solid, isHovered ? 0.14 : 0),
          borderRadius: BorderRadius.circular(radius),
        ),
        child: AnimatedDefaultTextStyle(
          duration: duration,
          curve: Curves.ease,
          style: AppTextStyles.strongOf(
            context,
          ).copyWith(color: isChosen ? hue.onSolid : hue.ink),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              SizedBox(
                width: double.infinity,
                height: 28,
                child: ToneWave(
                  tone: tone,
                  color: isChosen ? hue.onSolid : hue.line,
                  isRunning: isRunning,
                ),
              ),
              Text(AppLocalizations.of(context)!.correctionVariantLabel(tone)),
            ],
          ),
        ),
      ),
    );
  }
}
