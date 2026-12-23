import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_menu.dart';
import 'package:make_it_sound_natural/widgets/app_menu_button.dart';
import 'package:make_it_sound_natural/widgets/app_off_fade.dart';
import 'package:make_it_sound_natural/widgets/name_text.dart';

/// A line in the menu of an [AppPopupSelect]: a choice or a title.
typedef AppPopupEntry<T> = AppMenuEntry<T>;

/// A choice of an [AppPopupSelect].
typedef AppPopupOption<T> = AppMenuItem<T>;

/// A title in the menu of an [AppPopupSelect].
typedef AppPopupHeader<T> = AppMenuHeading<T>;

/// Shows one of many values and opens a menu to choose another one.
///
/// The colours come from the nearest [AppHueScope]. As long as nothing is
/// chosen it is filled with pink, the colour of everything that is missing.
class AppPopupSelect<T> extends StatelessWidget {
  /// Creates a select.
  const AppPopupSelect({
    required this.value,
    required this.options,
    required this.onChanged,
    super.key,
    this.monospaceLabels = false,
    this.placeholder,
    this.shrinkWrap = false,
    this.enabled = true,
    this.semanticLabel,
    this.label,
  });

  /// Currently selected value.
  final T? value;

  /// Entries, in display order, optionally including group headings.
  final List<AppPopupEntry<T>> options;

  /// Called with the chosen value.
  final ValueChanged<T> onChanged;

  /// Has no effect: the app has one font. Some callers still set it.
  final bool monospaceLabels;

  /// Shown when nothing is selected.
  final String? placeholder;

  /// Sizes the control to its label instead of filling the available width.
  ///
  /// Needed where the control sits inline in an unbounded row, which cannot
  /// give a flexible child any width to expand into.
  final bool shrinkWrap;

  /// Whether the menu can be opened.
  ///
  /// A disabled select must not open at all: swallowing the choice after the
  /// menu has been used reads as the app ignoring the user.
  final bool enabled;

  /// What is chosen here, for a screen reader. By default the [label].
  final String? semanticLabel;

  /// Name above the value. With it the select looks like a field of a dialog.
  final String? label;

  AppPopupOption<T>? get _chosen {
    for (final option in options) {
      if (option is AppPopupOption<T> && option.value == value) return option;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final chosen = _chosen;
    final words = chosen?.label ?? placeholder ?? '';
    final label = this.label;
    return AppMenuButton<T>(
      entries: options,
      selected: value,
      onSelected: onChanged,
      semanticLabel: semanticLabel ?? label,
      semanticValue: words,
      isEnabled: enabled,
      radius: label == null ? null : _FieldLook.radius,
      builder: (context, state) => label == null
          ? _PillLook(
              words: words,
              detail: chosen?.detail,
              isChosen: chosen != null,
              isEnabled: enabled,
              isActive: state.isHovered || state.isOpen,
              shrinkWrap: shrinkWrap,
            )
          : _FieldLook(
              label: label,
              words: words,
              detail: chosen?.detail,
              isEnabled: enabled,
              isHovered: state.isHovered,
              isFocused: state.isFocused,
            ),
    );
  }
}

const double _gap = 12;

/// The control between the settings.
class _PillLook extends StatelessWidget {
  const _PillLook({
    required this.words,
    required this.detail,
    required this.isChosen,
    required this.isEnabled,
    required this.isActive,
    required this.shrinkWrap,
  });

  final String words;
  final String? detail;
  final bool isChosen;
  final bool isEnabled;
  final bool isActive;
  final bool shrinkWrap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hue = isChosen ? AppHueScope.of(context) : palette.pink;
    final ink = isChosen ? palette.ink : hue.onSolid;
    final detail = this.detail;
    final text = NameText(
      words,
      maxLines: 1,
      style: AppTextStyles.strongOf(context).copyWith(color: ink),
    );
    return AppOffFade(
      isOff: !isEnabled,
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(
          end: isChosen
              ? Color.lerp(hue.field, hue.solid, isActive ? 0.09 : 0)
              : hue.solid,
        ),
        duration: AppMotion.of(context, AppMotion.fast),
        curve: Curves.ease,
        builder: (context, fill, child) => Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 16, 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(24),
          ),
          child: child,
        ),
        child: Row(
          mainAxisSize: shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
          children: [
            if (shrinkWrap) text else Expanded(child: text),
            if (detail != null) ...[
              const SizedBox(width: _gap),
              Text(detail, style: AppTextStyles.smallOf(context)),
            ],
            const SizedBox(width: _gap),
            AppIcon(
              AppIcons.chevronDown,
              size: 18,
              stroke: 2.2,
              color: ink,
            ),
          ],
        ),
      ),
    );
  }
}

/// The control between the fields of a dialog. It looks like one of them.
class _FieldLook extends StatelessWidget {
  const _FieldLook({
    required this.label,
    required this.words,
    required this.detail,
    required this.isEnabled,
    required this.isHovered,
    required this.isFocused,
  });

  final String label;
  final String words;
  final String? detail;
  final bool isEnabled;
  final bool isHovered;
  final bool isFocused;

  static const double radius = 20;

  @override
  Widget build(BuildContext context) {
    final small = AppTextStyles.smallOf(context);
    final detail = this.detail;
    return _FieldBox(
      isEnabled: isEnabled,
      isHovered: isHovered,
      isFocused: isFocused,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(20, 10, 16, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: small.copyWith(
                      fontWeight: FontWeight.w500,
                      height: 1.4,
                    ),
                  ),
                  NameText(
                    words,
                    maxLines: 1,
                    style: AppTextStyles.sayOf(context),
                  ),
                ],
              ),
            ),
            if (detail != null) ...[
              const SizedBox(width: _gap),
              Text(detail, style: small),
            ],
            const SizedBox(width: _gap),
            // A little lower than the middle, because the name above the value
            // is smaller than the value.
            const Padding(
              padding: EdgeInsets.only(top: 1),
              child: AppIcon(AppIcons.chevronDown, size: 18, stroke: 2.2),
            ),
          ],
        ),
      ),
    );
  }
}

/// The fill and the frame of a [_FieldLook].
class _FieldBox extends StatelessWidget {
  const _FieldBox({
    required this.isEnabled,
    required this.isHovered,
    required this.isFocused,
    required this.child,
  });

  final bool isEnabled;
  final bool isHovered;
  final bool isFocused;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hue = AppHueScope.of(context);
    final fast = AppMotion.of(context, AppMotion.fast);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: isHovered && !isFocused ? 0.07 : 0),
      duration: fast,
      curve: Curves.ease,
      builder: (context, hover, child) => TweenAnimationBuilder<double>(
        tween: Tween(end: isFocused ? 1 : 0),
        duration: fast,
        curve: Curves.ease,
        builder: (context, focus, child) => DecoratedBox(
          decoration: BoxDecoration(
            color: isEnabled
                ? Color.lerp(hue.field, hue.solid, hover)
                : Color.lerp(palette.raised, palette.grey, 0.15),
            borderRadius: BorderRadius.circular(_FieldLook.radius),
            border: focus == 0
                ? null
                : Border.all(
                    color: hue.solid.withValues(alpha: focus),
                    width: 3 * focus,
                  ),
          ),
          child: child,
        ),
        child: child,
      ),
      child: child,
    );
  }
}
