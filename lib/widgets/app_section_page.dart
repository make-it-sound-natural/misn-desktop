import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_overhang.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_settings_section.dart';
import 'package:make_it_sound_natural/widgets/window_drag_area.dart';

/// The page of one section of the settings: its title, a line about it, and
/// its rows. All of it scrolls.
///
/// The rows stand in a column in the middle. The window has no title bar, so
/// the title and the room around it move the window. Give every section a key
/// of its own, then a page always starts at its top.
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
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WindowDragArea(
              child: _PageTitle(title: title, note: note),
            ),
            _PageColumn(bottom: 56, children: children),
          ],
        ),
      ),
    );
  }
}

/// The title of the page, and what it is about.
class _PageTitle extends StatelessWidget {
  const _PageTitle({required this.title, required this.note});

  final String title;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return _PageColumn(
      // Leaves the top of the window to its buttons.
      top: 53,
      bottom: 14,
      children: [
        Semantics(
          header: true,
          child: AppParagraph(title, style: AppTextStyles.pageTitleOf(context)),
        ),
        if (note case final note?) ...[
          const SizedBox(height: 4),
          AppSettingsNote(child: AppParagraph(note)),
        ],
      ],
    );
  }
}

/// A part of the page from edge to edge, with a column in its middle.
class _PageColumn extends StatelessWidget {
  const _PageColumn({
    required this.bottom,
    required this.children,
    this.top = 0,
  });

  final double top;
  final double bottom;
  final List<Widget> children;

  static const double _width = 720;
  static const double _margin = 32;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        constraints: const BoxConstraints(maxWidth: _width + 2 * _margin),
        padding: EdgeInsets.fromLTRB(_margin, top, _margin, bottom),
        child: AppOverhangArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
  }
}
