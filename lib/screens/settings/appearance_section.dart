import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show Bidi;
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/appearance_preferences.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_segmented_control.dart';
import 'package:make_it_sound_natural/widgets/app_settings_rows.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/app_wave_slider.dart';

/// Settings section for the theme and the sizes of the text.
class AppearanceSettingsSection extends StatelessWidget {
  /// Creates the appearance settings section.
  const AppearanceSettingsSection({super.key});

  /// Waits for a change of the settings and says when it was not saved, or
  /// else [done].
  static Future<void> _follow(
    BuildContext context,
    Future<void> change, {
    String? done,
  }) async {
    final controller = AppearanceScope.controllerOf(context);
    await change;
    if (!context.mounted) return;
    if (controller.state == AppearanceControllerState.failed) {
      showAppToast(
        context,
        AppLocalizations.of(context)!.appearanceSaveFailed,
        kind: AppToastKind.error,
      );
    } else if (done != null) {
      showAppToast(context, done);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final controller = AppearanceScope.controllerOf(context);
    final preferences = controller.preferences;
    final body = AppTextStyles.bodyOf(context);

    return AppSettingsRows(
      children: [
        AppSettingsRow(
          title: l10n.appearanceTheme,
          subtitle: l10n.appearanceThemeHelper,
          trailing: AppSegmentedControl<AppearanceThemeMode>(
            key: const Key('appearanceThemeSelector'),
            semanticLabel: l10n.appearanceTheme,
            segments: [
              for (final mode in AppearanceThemeMode.values)
                AppSegment(
                  key: Key('appearanceTheme-${mode.value}'),
                  value: mode,
                  label: switch (mode) {
                    AppearanceThemeMode.system => l10n.appearanceThemeSystem,
                    AppearanceThemeMode.light => l10n.appearanceThemeLight,
                    AppearanceThemeMode.dark => l10n.appearanceThemeDark,
                  },
                ),
            ],
            selected: preferences.themeMode,
            onChanged: (mode) =>
                _follow(context, controller.setThemeMode(mode)),
          ),
        ),
        _FontSizeRow(
          key: const Key('appearance-menuFontSizeRow'),
          sliderKey: const Key('appearance-menuFontSize'),
          title: l10n.appearanceMenuFontSize,
          subtitle: l10n.appearanceMenuFontSizeHelper,
          sample: l10n.appearanceMenuFontSample,
          // What ordinary text of the menus gets at the size that is shown.
          sampleSizeOf: (size) =>
              body.fontSize! /
              AppTextStyles.scaleOf(context) *
              size /
              AppTextStyles.defaultMenuFontSize,
          value: preferences.menuFontSize,
          min: AppDefaults.menuFontSizeMin,
          max: AppDefaults.menuFontSizeMax,
          // This size changes the whole page, the slider too.
          isLate: true,
          onChanged: (size) =>
              _follow(context, controller.setMenuFontSize(size)),
        ),
        _FontSizeRow(
          key: const Key('appearance-editorFontSizeRow'),
          sliderKey: const Key('appearance-editorFontSize'),
          title: l10n.appearanceEditorFontSize,
          subtitle: l10n.appearanceEditorFontSizeHelper,
          sample: l10n.appearanceEditorFontSample,
          sampleSizeOf: (size) => size,
          value: preferences.editorFontSize,
          min: AppDefaults.editorFontSizeMin,
          max: AppDefaults.editorFontSizeMax,
          onChanged: (size) =>
              _follow(context, controller.setEditorFontSize(size)),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton(
              key: const Key('appearance-reset'),
              onPressed: () => _follow(
                context,
                controller.reset(),
                done: l10n.appearanceResetDone,
              ),
              child: AppButtonLabel(
                icon: AppIcons.undo,
                text: l10n.appearanceReset,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A text size with its slider and a line of text in that size.
class _FontSizeRow extends StatelessWidget {
  const _FontSizeRow({
    required this.sliderKey,
    required this.title,
    required this.subtitle,
    required this.sample,
    required this.sampleSizeOf,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    super.key,
    this.isLate = false,
  });

  final Key sliderKey;
  final String title;
  final String subtitle;
  final String sample;

  /// Font size of the sample for a value of the slider.
  final double Function(double value) sampleSizeOf;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final bool isLate;

  @override
  Widget build(BuildContext context) {
    final unit = AppLocalizations.of(context)!.pixelsUnit;
    final isMirrored = Directionality.of(context) == TextDirection.rtl;
    return AppSettingsRow(
      title: title,
      subtitle: subtitle,
      isWide: true,
      trailing: AppWaveSlider(
        key: sliderKey,
        value: value,
        min: min,
        max: max,
        isLate: isLate,
        semanticLabel: title,
        format: (size) {
          final text = '${size.toStringAsFixed(0)} $unit';
          // The number stands before its unit in Arabic, too.
          return isMirrored ? Bidi.enforceLtrInText(text) : text;
        },
        sampleBuilder: (context, shown) => Text(
          sample,
          style: AppTextStyles.bodyOf(
            context,
          ).copyWith(fontSize: sampleSizeOf(shown)),
        ),
        onChanged: onChanged,
      ),
    );
  }
}
