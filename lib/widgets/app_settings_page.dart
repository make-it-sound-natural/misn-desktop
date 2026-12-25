import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_overhang.dart';
import 'package:make_it_sound_natural/widgets/app_paragraph.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_settings_row.dart';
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

  /// Room above the title, where the window has its buttons.
  static const double _top = 53;

  @override
  Widget build(BuildContext context) {
    // The page is on the left then, below the buttons of the window.
    final isMirrored = Directionality.of(context) == TextDirection.rtl;
    const buttons = WindowDragArea.buttonsHeight;
    final page = AppFocusGroup(
      child: AppScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WindowDragArea(
              child: _PageTitle(
                title: title,
                note: note,
                top: isMirrored ? _top - buttons : _top,
              ),
            ),
            _PageColumn(bottom: 56, children: children),
          ],
        ),
      ),
    );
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
      child: isMirrored
          ? Column(
              children: [
                const WindowDragArea(
                  child: SizedBox(width: double.infinity, height: buttons),
                ),
                Expanded(
                  child: AppScrollEdges(isBelowFaded: false, child: page),
                ),
              ],
            )
          : page,
    );
  }
}

/// The title of the page, and what it is about.
class _PageTitle extends StatelessWidget {
  const _PageTitle({
    required this.title,
    required this.note,
    required this.top,
  });

  final String title;
  final String? note;
  final double top;

  @override
  Widget build(BuildContext context) {
    return _PageColumn(
      top: top,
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
