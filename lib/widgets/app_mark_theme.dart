import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';

/// The colours of the mark on the page: the six of the logo, and one for a
/// mark that shows a result.
abstract final class AppMarkTheme {
  /// The colours of a mark.
  ///
  /// [tint] is the colour of a whole mark that is off or shows a result, by
  /// default grey, see [tintOf]. [wave] is the wave of every other mark, by
  /// default the ink of the page.
  static AppMarkColors colorsOf(
    BuildContext context, {
    Color? tint,
    Color? wave,
  }) {
    final palette = AppPalette.of(context);
    return AppMarkColors(
      arcs: palette.ring,
      wave: wave ?? palette.ink,
      tint: tint ?? palette.grey,
    );
  }

  /// The one colour of a mark in this [pose].
  ///
  /// A success takes the colour of [hue]. An error is red like the logo, or
  /// pink when [hue] is pink: then something is missing, nothing has failed.
  static Color tintOf(
    BuildContext context, {
    required AppMarkPose pose,
    required AppHue hue,
  }) {
    final palette = AppPalette.of(context);
    return switch (pose) {
      AppMarkPose.success => hue.line,
      AppMarkPose.error when hue == palette.pink => hue.line,
      AppMarkPose.error => palette.ring.first,
      _ => palette.grey,
    };
  }
}
