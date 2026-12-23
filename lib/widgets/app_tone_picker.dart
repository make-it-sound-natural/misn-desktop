import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// How the four fields of an [AppTonePicker] are arranged.
enum AppTonePickerLayout {
  /// Low fields with the wave beside the name: two in a row, or one where
  /// there is less room. They get at most 560 px wide.
  fields,

  /// High fields with the wave above the name, over the whole width: four in a
  /// row, or two where the longest name would not fit.
  columns,
}

/// The four styles to choose from, each a field in its colour with its wave.
///
/// The wave of a field runs under the pointer and while the keyboard is on it.
class AppTonePicker extends StatelessWidget {
  /// Creates the choice. Without [onChanged] nothing can be chosen.
  const AppTonePicker({
    required this.value,
    required this.onChanged,
    super.key,
    this.semanticLabel,
    this.layout = AppTonePickerLayout.fields,
  });

  /// The chosen style.
  final CorrectionVariantKind? value;

  /// Called with the style that somebody picks.
  final ValueChanged<CorrectionVariantKind>? onChanged;

  /// What is chosen here, for screen readers.
  final String? semanticLabel;

  /// How the fields are arranged.
  final AppTonePickerLayout layout;

  static const double _gap = 8;

  /// [scale] is the size of the letters, see [AppTextStyles.scaleOf].
  int _columnsIn(double width, double scale) => switch (layout) {
    AppTonePickerLayout.fields => width >= 440 * scale + _gap ? 2 : 1,
    // The longest name, the Russian one for balanced, needs this much.
    AppTonePickerLayout.columns => width >= 532 * scale + 122 ? 4 : 2,
  };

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
            final width = switch (layout) {
              AppTonePickerLayout.fields => math.min<double>(
                constraints.maxWidth,
                560,
              ),
              AppTonePickerLayout.columns => constraints.maxWidth,
            };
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
                      layout: layout,
                      isChosen: tone == value,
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
    required this.layout,
    required this.isChosen,
    required this.onTap,
  });

  final CorrectionVariantKind tone;
  final AppTonePickerLayout layout;
  final bool isChosen;
  final VoidCallback? onTap;

  @override
  State<_ToneField> createState() => _ToneFieldState();
}

class _ToneFieldState extends State<_ToneField>
    with RadioClient<CorrectionVariantKind> {
  /// A pointer that somebody has left on the field is no reason to draw for
  /// hours: after this time without a movement the wave comes to rest.
  static const Duration _patience = Duration(seconds: 10);

  @override
  final FocusNode focusNode = FocusNode();
  Timer? _rest;
  bool _isAwake = false;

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
    _rest?.cancel();
    focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    if (focusNode.hasFocus) _wake();
  }

  void _wake() {
    _rest?.cancel();
    _rest = Timer(_patience, () => setState(() => _isAwake = false));
    if (!_isAwake) setState(() => _isAwake = true);
  }

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => _wake(),
      onHover: (_) => _wake(),
      child: Semantics(
        container: true,
        inMutuallyExclusiveGroup: true,
        checked: widget.isChosen,
        // VoiceOver reads this one.
        selected: widget.isChosen,
        enabled: widget.onTap != null,
        child: AppTap(
          onTap: widget.onTap,
          focusNode: focusNode,
          radius: _ToneFieldLook.radius,
          builder: (context, state) => _ToneFieldLook(
            tone: widget.tone,
            layout: widget.layout,
            isChosen: widget.isChosen,
            isEnabled: widget.onTap != null,
            isHovered: state.isHovered,
            isRunning:
                _isAwake &&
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
    required this.layout,
    required this.isChosen,
    required this.isEnabled,
    required this.isHovered,
    required this.isRunning,
  });

  static const double radius = 22;

  final CorrectionVariantKind tone;
  final AppTonePickerLayout layout;
  final bool isChosen;
  final bool isEnabled;
  final bool isHovered;

  /// Whether the wave travels.
  final bool isRunning;

  @override
  Widget build(BuildContext context) {
    final hue = AppPalette.of(context).ofTone(tone);
    final duration = AppMotion.of(context, AppMotion.fast);
    final isLow = layout == AppTonePickerLayout.fields;
    final wave = ToneWave(
      tone: tone,
      color: isChosen ? hue.onSolid : hue.line,
      isRunning: isRunning,
    );
    final name = Text(
      AppLocalizations.of(context)!.correctionVariantLabel(tone),
    );
    return Opacity(
      opacity: isEnabled ? 1 : 0.45,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.ease,
        constraints: const BoxConstraints(minHeight: 64),
        padding: isLow
            ? const EdgeInsets.symmetric(horizontal: 18, vertical: 10)
            : const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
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
          child: isLow
              ? Row(
                  spacing: 16,
                  children: [
                    SizedBox(width: 64, height: 24, child: wave),
                    Flexible(child: name),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    SizedBox(width: double.infinity, height: 28, child: wave),
                    name,
                  ],
                ),
        ),
      ),
    );
  }
}
