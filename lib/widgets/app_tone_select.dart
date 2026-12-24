import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_menu_button.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// Shows the style that is pasted by itself, in its colour and with its wave,
/// and opens a menu to choose another one.
class AppToneSelect extends StatefulWidget {
  /// Creates the control.
  const AppToneSelect({
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// The chosen style.
  final CorrectionVariantKind value;

  /// Called with the style chosen from the menu.
  final ValueChanged<CorrectionVariantKind> onChanged;

  @override
  State<AppToneSelect> createState() => _AppToneSelectState();
}

class _AppToneSelectState extends State<AppToneSelect> {
  /// Room for the longest name, so that the control keeps its width.
  late double _nameWidth;

  /// The style before the last choice. Its colour fades into the new one.
  late CorrectionVariantKind _before = widget.value;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final l10n = AppLocalizations.of(context)!;
    _nameWidth = CorrectionVariantKind.values
        .map((tone) => _widthOf(l10n.correctionVariantLabel(tone)))
        .reduce(math.max);
  }

  double _widthOf(String name) {
    final painter = TextPainter(
      text: TextSpan(text: name, style: AppTextStyles.strongOf(context)),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.localeOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  void didUpdateWidget(AppToneSelect oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) _before = oldWidget.value;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tone = widget.value;
    final name = l10n.correctionVariantLabel(tone);
    return AppMenuButton<CorrectionVariantKind>(
      entries: [
        for (final tone in CorrectionVariantKind.values)
          AppMenuItem(
            value: tone,
            label: l10n.correctionVariantLabel(tone),
            tone: tone,
          ),
      ],
      selected: tone,
      onSelected: widget.onChanged,
      semanticLabel: l10n.autoApplyVariant,
      semanticValue: name,
      // Small letters save little here: the waves keep their size.
      menuWidth: 280 * math.max(1, AppTextStyles.scaleOf(context)),
      alignsEnd: true,
      builder: (context, state) => AppPressScale(
        isPressed: state.isPressed,
        child: _ToneFill(
          tone: tone,
          before: _before,
          isActive: state.isHovered || state.isOpen,
          child: _ToneName(tone: tone, name: name, width: _nameWidth),
        ),
      ),
    );
  }
}

/// The fill of the control. It is a little stronger below the pointer.
class _ToneFill extends StatelessWidget {
  const _ToneFill({
    required this.tone,
    required this.before,
    required this.isActive,
    required this.child,
  });

  final CorrectionVariantKind tone;
  final CorrectionVariantKind before;
  final bool isActive;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final duration = AppMotion.of(context, AppMotion.fast);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isActive ? 0.14 : 0),
      duration: duration,
      curve: Curves.ease,
      builder: (context, strength, child) {
        Color fillOf(CorrectionVariantKind tone) {
          final hue = palette.ofTone(tone);
          return Color.lerp(hue.field, hue.solid, strength)!;
        }

        return TweenAnimationBuilder<double>(
          key: ValueKey(tone),
          tween: Tween(begin: 0, end: 1),
          duration: duration,
          curve: Curves.ease,
          builder: (context, share, child) => DecoratedBox(
            decoration: ShapeDecoration(
              color: Color.lerp(fillOf(before), fillOf(tone), share),
              shape: const StadiumBorder(),
            ),
            child: child,
          ),
          child: child,
        );
      },
      child: child,
    );
  }
}

/// The wave of the style, its name, and the sign that there is a menu.
class _ToneName extends StatelessWidget {
  const _ToneName({
    required this.tone,
    required this.name,
    required this.width,
  });

  final CorrectionVariantKind tone;
  final String name;
  final double width;

  static const double _gap = 9;

  @override
  Widget build(BuildContext context) {
    final hue = AppPalette.of(context).ofTone(tone);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 7, 10, 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 40,
              height: 14,
              child: ToneWave(tone: tone, color: hue.line),
            ),
            const SizedBox(width: _gap),
            SizedBox(
              width: width,
              child: Text(
                name,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: AppTextStyles.strongOf(
                  context,
                ).copyWith(color: hue.ink),
              ),
            ),
            const SizedBox(width: _gap),
            AppIcon(
              AppIcons.chevronDown,
              size: 16,
              stroke: 2.4,
              color: hue.ink,
            ),
          ],
        ),
      ),
    );
  }
}
