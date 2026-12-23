import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_note.dart';

/// Which status a banner carries.
enum AppInlineBannerKind {
  /// Something needs attention before the feature works.
  warning,

  /// Something failed.
  error,
}

/// An [AppNote] for the screens that know nothing but the kind of a problem.
class AppInlineBanner extends StatelessWidget {
  /// Creates an inline status banner.
  const AppInlineBanner({
    required this.icon,
    required this.message,
    required this.kind,
    super.key,
    this.title,
    this.actions = const [],
  });

  /// Glyph of the old look. The colour of the note says the same.
  final IconData icon;

  /// Body copy.
  final String message;

  /// Status this banner carries.
  final AppInlineBannerKind kind;

  /// Optional heading.
  final String? title;

  /// Trailing controls.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final isError = kind == AppInlineBannerKind.error;
    return AppNote(
      message: message,
      title: title,
      hue: isError ? palette.red : palette.pink,
      sign: isError ? AppMarkPose.error : null,
      actions: actions,
    );
  }
}
