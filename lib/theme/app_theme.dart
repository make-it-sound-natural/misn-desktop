import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// Theme of the app. The colours are in [AppPalette], the looks of the buttons
/// in [AppButtonStyles].
abstract final class AppTheme {
  /// Light theme for a chosen menu font size.
  static ThemeData light({required double menuFontSize}) => _build(
    AppPalette.light,
    menuFontSize,
  );

  /// Dark theme for a chosen menu font size.
  static ThemeData dark({required double menuFontSize}) => _build(
    AppPalette.dark,
    menuFontSize,
  );

  /// [theme] with buttons that look like [styles], and with the veil in their
  /// colour behind every dialog that is opened from there.
  static ThemeData withButtons(ThemeData theme, AppButtonStyles styles) {
    final hue = styles.hue;
    return theme.copyWith(
      dialogTheme: DialogThemeData(barrierColor: veilOf(styles.palette, hue)),
      filledButtonTheme: FilledButtonThemeData(style: styles.solid),
      outlinedButtonTheme: OutlinedButtonThemeData(style: styles.soft),
      textButtonTheme: TextButtonThemeData(style: styles.bare),
      iconButtonTheme: IconButtonThemeData(style: styles.round),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: styles.palette.ink,
        selectionColor: hue.solid.withValues(alpha: 0.26),
        selectionHandleColor: hue.solid,
      ),
    );
  }

  /// The veil between the window and a dialog in the colour [hue]: a light
  /// mist, so that the window stays bright behind it, or a dark one.
  static Color veilOf(AppPalette palette, AppHue hue) => palette.isDark
      ? Color.lerp(_night, hue.field, 0.45)!.withValues(alpha: 0.8)
      : hue.field.withValues(alpha: 0.84);

  static const Color _night = Color(0xFF08090A);

  static ThemeData _build(AppPalette palette, double menuFontSize) {
    final scale = menuFontSize / AppTextStyles.defaultMenuFontSize;
    final text = AppTextStyles.themeFor(palette, scale);
    final theme = ThemeData(
      brightness: palette.isDark ? Brightness.dark : Brightness.light,
      colorScheme: _schemeOf(palette),
      extensions: [palette],
      fontFamily: AppFonts.family,
      fontFamilyFallback: AppFonts.fallback,
      textTheme: text,
      primaryTextTheme: text,
      scaffoldBackgroundColor: palette.page,
      canvasColor: palette.page,
      dividerColor: palette.line,
      disabledColor: palette.dim,
      // A Mac has no ink that spreads from the pointer. The controls show
      // the pointer themselves.
      splashFactory: NoSplash.splashFactory,
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      // The sizes of the design are exact, so nothing may tighten them.
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      dividerTheme: DividerThemeData(
        color: palette.line,
        thickness: 1,
        space: 1,
      ),
      iconTheme: IconThemeData(color: palette.ink, size: 18),
      inputDecorationTheme: InputDecorationTheme(
        isCollapsed: true,
        border: InputBorder.none,
        hintStyle: TextStyle(color: palette.dim),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: palette.ink),
      tooltipTheme: _tooltipFor(palette, text.bodySmall!, scale),
      scrollbarTheme: const ScrollbarThemeData(
        thickness: WidgetStatePropertyAll(6),
        radius: Radius.circular(3),
        crossAxisMargin: 3,
        thumbColor: WidgetStatePropertyAll(Color(0x73808080)),
        trackVisibility: WidgetStatePropertyAll(false),
      ),
    );
    return withButtons(
      theme,
      AppButtonStyles(palette: palette, hue: palette.neutral, scale: scale),
    );
  }

  /// Dark words that name what the pointer rests on, 6 px below it.
  ///
  /// Flutter keeps a tooltip 10 px away from the edges of the window. That
  /// would push it aside below the buttons in the corners. So the box is
  /// [_tooltipRim] px smaller than it looks and paints the rest as its shadow.
  static TooltipThemeData _tooltipFor(
    AppPalette palette,
    TextStyle words,
    double scale,
  ) {
    const gap = 6.0;
    // Measured from the middle of the target. Most of them are round buttons.
    final buttonRadius = 11 + 7 * scale;
    return TooltipThemeData(
      waitDuration: const Duration(milliseconds: 420),
      exitDuration: Duration.zero,
      constraints: const BoxConstraints(maxWidth: 320 - 2 * _tooltipRim),
      padding: const EdgeInsets.symmetric(
        horizontal: 12 - _tooltipRim,
        vertical: 6 - _tooltipRim,
      ),
      margin: EdgeInsets.zero,
      verticalOffset: buttonRadius + gap + _tooltipRim,
      decoration: BoxDecoration(
        color: palette.night.solid,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(color: palette.night.solid, spreadRadius: _tooltipRim),
        ],
      ),
      textStyle: words.copyWith(color: palette.night.onSolid),
    );
  }

  static const double _tooltipRim = 4;

  /// The roles of Material for the widgets of Flutter that have no theme of
  /// their own. Nothing is mixed from a seed: that would tint the greys.
  static ColorScheme _schemeOf(AppPalette palette) {
    final base = palette.isDark
        ? const ColorScheme.dark()
        : const ColorScheme.light();
    return base.copyWith(
      primary: palette.ink,
      onPrimary: palette.page,
      primaryContainer: palette.mute,
      onPrimaryContainer: palette.ink,
      secondary: palette.ink,
      onSecondary: palette.page,
      secondaryContainer: palette.mute,
      onSecondaryContainer: palette.ink,
      surface: palette.page,
      onSurface: palette.ink,
      onSurfaceVariant: palette.dim,
      surfaceContainerLowest: palette.mute,
      surfaceContainerLow: palette.mute,
      surfaceContainer: palette.mute,
      surfaceContainerHigh: palette.muteStrong,
      surfaceContainerHighest: palette.muteStrong,
      surfaceTint: Colors.transparent,
      outline: palette.line,
      outlineVariant: palette.line,
      error: palette.bad,
      onError: palette.page,
    );
  }
}

/// Colours of a state for the screens that have not moved to [AppPalette] yet.
@immutable
class AppStatusColors {
  /// Takes the colours from [palette].
  AppStatusColors(AppPalette palette)
    : success = palette.green.ink,
      warning = palette.pink.ink,
      error = palette.bad,
      successContainer = palette.green.field,
      warningContainer = palette.pink.field,
      errorContainer = palette.red.field,
      onStatus = palette.page;

  /// The colours of the current theme.
  factory AppStatusColors.of(BuildContext context) =>
      AppStatusColors(AppPalette.of(context));

  /// Something is done.
  final Color success;

  /// Something is missing.
  final Color warning;

  /// Something failed.
  final Color error;

  /// Field below [success].
  final Color successContainer;

  /// Field below [warning].
  final Color warningContainer;

  /// Field below [error].
  final Color errorContainer;

  /// Words on [success], [warning], and [error].
  final Color onStatus;
}
