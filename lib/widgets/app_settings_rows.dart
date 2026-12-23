import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';

/// Rows below each other, with hairlines between them.
class AppSettingsRows extends StatelessWidget {
  /// Creates a list of rows.
  const AppSettingsRows({required this.children, super.key});

  /// The rows.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in children.indexed) ...[
          if (i > 0) const AppSettingsDivider(),
          row,
        ],
      ],
    );
  }
}

/// The title of a group of rows on a page, with the buttons that belong to the
/// whole group. A hairline parts it from what stands above.
class AppSettingsGroup extends StatelessWidget {
  /// Creates the title of a group.
  const AppSettingsGroup({
    required this.title,
    super.key,
    this.note,
    this.actions = const [],
  });

  /// Name of the group.
  final String title;

  /// Explanation below the name.
  final String? note;

  /// Buttons for the whole group.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppSettingsDivider(),
          const SizedBox(height: 30),
          Semantics(
            header: true,
            child: AppParagraph(
              title,
              style: AppTextStyles.groupTitleOf(context),
            ),
          ),
          if (note case final note?) ...[
            const SizedBox(height: 4),
            AppSettingsNote(child: AppParagraph(note)),
          ],
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
          ],
        ],
      ),
    );
  }
}
