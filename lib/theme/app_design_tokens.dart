import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/constants/app_defaults.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// The text roles of the app.
///
/// Every size follows the menu font size that the user has chosen. The text in
/// the editors and in the variants has a size of its own, see
/// `AppearancePreferences.editorFontSize`.
abstract final class AppTextStyles {
  /// Menu font size at which the sizes below are what they are in the design.
  static const double defaultMenuFontSize = AppDefaults.menuFontSize;

  static const double _bodySize = 13.5;

  /// The chosen menu font size compared with the default one.
  static double scaleOf(BuildContext context) =>
      (Theme.of(context).textTheme.bodyMedium?.fontSize ?? _bodySize) /
      _bodySize;

  /// Ordinary text.
  static TextStyle bodyOf(BuildContext context) =>
      Theme.of(context).textTheme.bodyMedium!;

  /// Ordinary text that stands out: names, buttons, chosen things.
  static TextStyle strongOf(BuildContext context) =>
      bodyOf(context).copyWith(fontWeight: FontWeight.w500);

  /// Explanations beside ordinary text.
  static TextStyle dimOf(BuildContext context) => bodyOf(context).copyWith(
    color: Theme.of(context).colorScheme.onSurfaceVariant,
  );

  /// Small text: notes below a field, details of a row. It never gets smaller
  /// than 11 px.
  static TextStyle smallOf(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall!;

  /// Sentences in a dialog, and what is typed there.
  static TextStyle sayOf(BuildContext context) =>
      Theme.of(context).textTheme.bodyLarge!;

  /// Title of a page of the settings.
  static TextStyle pageTitleOf(BuildContext context) =>
      Theme.of(context).textTheme.headlineMedium!;

  /// Title of a dialog.
  static TextStyle dialogTitleOf(BuildContext context) =>
      Theme.of(context).textTheme.headlineSmall!;

  /// Title of rows that belong together.
  static TextStyle groupTitleOf(BuildContext context) =>
      Theme.of(context).textTheme.titleLarge!;

  /// Name of one setting, and the name of the app in the header.
  static TextStyle rowTitleOf(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium!;

  /// The roles for a page in the colours of [palette]. [scale] is the chosen
  /// menu font size compared with the default one.
  static TextTheme themeFor(AppPalette palette, double scale) {
    TextStyle role(
      double size, {
      double height = 1.45,
      FontWeight weight = FontWeight.w400,
      Color? color,
    }) => TextStyle(
      fontFamily: AppFonts.family,
      fontFamilyFallback: AppFonts.fallback,
      fontSize: size,
      fontWeight: weight,
      // The engine puts the letters on a whole point, so a line has to be a
      // whole number of points high. Otherwise the letters stand up to a point
      // higher in one role than in the role beside it.
      height: (size * height).roundToDouble() / size,
      letterSpacing: 0,
      // Text stands in the middle of its line, as in the design.
      leadingDistribution: TextLeadingDistribution.even,
      color: color ?? palette.ink,
    );

    const title = FontWeight.w600;
    const strong = FontWeight.w500;
    final body = _bodySize * scale;
    final small = math.max<double>(11, 12 * scale);
    return TextTheme(
      displayLarge: role(36 * scale, height: 1.25, weight: title),
      displayMedium: role(36 * scale, height: 1.25, weight: title),
      displaySmall: role(36 * scale, height: 1.25, weight: title),
      headlineLarge: role(
        math.min(28 * scale, 36),
        height: 1.25,
        weight: title,
      ),
      headlineMedium: role(
        math.min(28 * scale, 36),
        height: 1.25,
        weight: title,
      ),
      headlineSmall: role(
        math.min(22 * scale, 28),
        height: 1.25,
        weight: title,
      ),
      titleLarge: role(18 * scale, height: 1.35, weight: title),
      titleMedium: role(15 * scale, height: 1.4, weight: title),
      titleSmall: role(body, weight: strong),
      bodyLarge: role(14.5 * scale, height: 1.5),
      bodyMedium: role(body),
      bodySmall: role(small, color: palette.dim),
      labelLarge: role(body, height: 1.35, weight: strong),
      labelMedium: role(small, weight: strong),
      labelSmall: role(small, weight: strong),
    );
  }
}
