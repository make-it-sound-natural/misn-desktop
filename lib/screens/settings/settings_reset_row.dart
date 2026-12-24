import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/widgets/app_button_label.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';

/// The last row of some settings: a button that puts all of them back to what
/// they were at first.
class SettingsResetRow extends StatelessWidget {
  /// Creates the row below the settings [id].
  const SettingsResetRow({
    required this.id,
    required this.label,
    required this.onReset,
    super.key,
  });

  /// The first part of the key of the button.
  final String id;

  /// The words on the button.
  final String label;

  /// Puts the settings back.
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: OutlinedButton(
        key: Key('$id-reset'),
        onPressed: onReset,
        child: AppButtonLabel(icon: AppIcons.undo, text: label),
      ),
    ),
  );
}
