import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// Shared layout, radius, size, and typography tokens for desktop UI.
abstract final class AppSpacing {
  /// 4 px spacing token.
  static const double xxs = 4;

  /// 6 px spacing token.
  ///
  /// Half-step between [xxs] and [xs]. The compact desktop density needs 2 px
  /// granularity below 8 px: badge insets and tight vertical stacks land here.
  static const double xxsPlus = 6;

  /// 8 px spacing token.
  static const double xs = 8;

  /// 10 px spacing token — half-step between [xs] and [sm].
  static const double xsPlus = 10;

  /// 12 px spacing token.
  static const double sm = 12;

  /// 14 px spacing token — half-step between [sm] and [md].
  ///
  /// The shared vertical padding of fields, variant cards, and skeletons; the
  /// value is load-bearing, so it is named rather than snapped to 16.
  static const double smPlus = 14;

  /// 16 px spacing token.
  static const double md = 16;

  /// 20 px spacing token.
  static const double lg = 20;

  /// 24 px spacing token.
  static const double xl = 24;

  /// 32 px spacing token.
  static const double xxl = 32;
}

/// Shared corner radii.
abstract final class AppRadius {
  /// 5 px radius, for keycap chips and other small inline pills.
  static const double xs = 5;

  /// 8 px radius.
  static const double sm = 8;

  /// 10 px radius.
  static const double md = 10;

  /// 12 px radius.
  static const double lg = 12;

  /// 14 px radius.
  static const double xl = 14;

  /// 16 px radius.
  static const double xxl = 16;
}

/// Shared fixed dimensions and responsive width caps.
abstract final class AppSizes {
  /// Main macOS window header height.
  ///
  /// Matches AppKit's compact unified toolbar: this band carries one small
  /// control, not a full toolbar's worth.
  static const double headerHeight = 40;

  /// Segmented tab height.
  static const double tabHeight = 40;

  /// Segmented tab width.
  static const double tabWidth = 96;

  /// Widest the Rewrite content grows before it stops filling the window.
  ///
  /// Caps each column near 500pt, which keeps the rewrite text inside a
  /// readable measure on a large display.
  static const double rewriteMaxContentWidth = 1240;

  /// Header leading inset that clears macOS traffic-light controls.
  ///
  /// The cluster's right edge sits at 69pt; AppKit's own toolbars start their
  /// first item near 80pt. The lights do not move when the window widens, so
  /// this inset is fixed.
  static const double headerTrafficLightInset = 80;

  /// Compact desktop row height.
  static const double compactRowHeight = 52;

  /// Settings row height.
  static const double settingsRowHeight = 60;

  /// Small icon tile.
  static const double iconTileSmall = 44;

  /// Dialog max width.
  static const double dialogMaxWidth = 720;

  /// Compact dialog max width.
  static const double dialogCompactMaxWidth = 560;

  /// Minimum form control width.
  static const double controlMinWidth = 420;

  /// Compact settings trailing control width.
  static const double settingsControlWidth = 280;

  /// Trailing control width where the value is a model id or a URL.
  ///
  /// Wider than [settingsControlWidth] because a monospaced slug does not
  /// ellipsise gracefully; named so the two widths are a documented choice
  /// rather than one section quietly disagreeing with the others.
  static const double settingsWideControlWidth = 320;

  /// Settings row glyph size.
  static const double rowIconSize = 22;

  /// Inline glyph beside body text (badges, hints, notes).
  static const double iconSm = 14;

  /// Default glyph inside compact controls and menu rows.
  static const double iconMd = 16;

  /// Glyph inside row actions, toasts, and dialog affordances.
  static const double iconLg = 18;

  /// Segmented tab height in the window header.
  ///
  /// Deliberately shorter than [tabHeight]: the header band is 40pt tall and
  /// the raised segment has to sit inside it with breathing room.
  static const double segmentedTabHeight = 28;

  /// Standard form control height (selects, inputs, secondary buttons).
  static const double controlHeight = 36;

  /// Primary call-to-action height on the Rewrite screen.
  static const double ctaHeight = 40;

  /// Widest the Settings content pane grows before it stops filling the pane.
  ///
  /// Without it the pane stretched to the window: on a wide display a row's
  /// title sat at one edge and its control at the other, while the Rewrite
  /// tab stayed capped — switching tabs read as switching apps.
  static const double settingsMaxContentWidth = 980;

  /// Settings sidebar row height.
  ///
  /// Its own token rather than borrowing [tabHeight], which documents itself
  /// as the segmented tab height — the sidebar's density was coupled to an
  /// unrelated control by accident.
  static const double sidebarRowHeight = 40;

  /// Settings sidebar width.
  static const double settingsSidebarWidth = 236;

  /// Floating toast width.
  static const double toastWidth = 420;
}

/// The text roles of the app.
///
/// Every size follows the menu font size that the user has chosen. The text in
/// the editors and in the variants has a size of its own, see
/// `AppearancePreferences.editorFontSize`.
abstract final class AppTextStyles {
  /// Menu font size at which the sizes below are what they are in the design.
  static const double defaultMenuFontSize = 14;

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

  /// Explanation below [rowTitleOf].
  static TextStyle rowSubtitleOf(BuildContext context) => dimOf(context);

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
      height: height,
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

  /// Uppercase heading of the old main screen.
  static TextStyle eyebrowOf(BuildContext context) => smallOf(context);

  /// Title of a section in the old settings.
  static TextStyle settingsHeaderOf(BuildContext context) =>
      groupTitleOf(context);

  /// Ids of models and addresses in the old settings.
  static TextStyle monoOf(BuildContext context) => bodyOf(context);

  /// Details of a model in the old settings.
  static TextStyle monoDetailOf(BuildContext context) => smallOf(context);

  /// Words on a control of the old screens.
  static TextStyle controlOf(BuildContext context) => strongOf(context);

  /// Font of the ids in the old settings.
  static const String monoFontFamily = AppFonts.family;
}
