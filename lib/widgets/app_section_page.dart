import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_overhang.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';

/// The page of one section of the settings: its title, a line about it, and
/// its rows. All of it scrolls.
///
/// The rows stand in a column in the middle. Give every section a key of its
/// own, then a page always starts at its top.
class AppSettingsPage extends StatelessWidget {
  /// Creates the page of a section.
  const AppSettingsPage({
    required this.title,
    required this.children,
    super.key,
    this.note,
    this.isTurned = false,
  });

  /// Name of the section.
  final String title;

  /// What the section is about.
  final String? note;

  /// Rows, groups, and notes.
  final List<Widget> children;

  /// Whether the page takes the place of the page of another section. Then it
  /// comes in with a short movement.
  final bool isTurned;

  static const double _columnWidth = 720;
  static const double _margin = 32;

  /// Leaves the top of the window to its buttons and to dragging it.
  static const double _top = 53;

  static const Duration _turn = Duration(milliseconds: 180);

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: isTurned ? 0 : 1, end: 1),
      duration: AppMotion.of(context, _turn),
      curve: AppMotion.curve,
      builder: (context, shown, page) => Opacity(
        opacity: shown,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - shown)),
          child: page,
        ),
      ),
      child: SingleChildScrollView(
        child: Align(
          alignment: Alignment.topCenter,
          child: Container(
            constraints: const BoxConstraints(
              maxWidth: _columnWidth + 2 * _margin,
            ),
            padding: const EdgeInsets.fromLTRB(_margin, _top, _margin, 56),
            child: AppOverhangArea(child: _buildColumn(context)),
          ),
        ),
      ),
    );
  }

  Widget _buildColumn(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: AppParagraph(title, style: AppTextStyles.pageTitleOf(context)),
        ),
        if (note case final note?) ...[
          const SizedBox(height: 4),
          AppSettingsNote(child: AppParagraph(note)),
        ],
        const SizedBox(height: 14),
        ...children,
      ],
    );
  }
}
