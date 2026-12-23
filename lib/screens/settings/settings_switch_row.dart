import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/app_switch.dart';

/// A setting that is on or off.
///
/// Its switch stands a little above the middle of the row, closer to the name.
class SettingsSwitchRow extends StatelessWidget {
  /// Creates the row of the setting [id].
  const SettingsSwitchRow({
    required this.id,
    required this.name,
    required this.note,
    required this.isOn,
    required this.onChanged,
    super.key,
  });

  /// The first part of the keys of the switch and of its empty place.
  final String id;

  /// Name of the setting, also for screen readers.
  final String name;

  /// What the setting does.
  final String note;

  /// Null until it is known. The place of the switch is empty until then.
  final bool? isOn;

  /// Null while the setting can not be changed.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => AppSettingsRow(
    title: name,
    subtitle: note,
    trailing: Padding(
      padding: EdgeInsets.only(bottom: 5.5 * AppTextStyles.scaleOf(context)),
      child: switch (isOn) {
        null => SizedBox.fromSize(
          key: Key('$id-placeholder'),
          size: AppSwitch.size,
        ),
        final isOn => Semantics(
          label: name,
          child: AppSwitch(
            key: Key('$id-switch'),
            value: isOn,
            onChanged: onChanged,
          ),
        ),
      },
    ),
  );
}
