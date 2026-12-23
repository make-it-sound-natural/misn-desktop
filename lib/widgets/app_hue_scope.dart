import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/theme/app_theme.dart';

/// Gives everything below it the colour of a style or of a settings section.
///
/// Buttons take their colours from the theme, so the scope changes the theme
/// for them. Every other widget asks [AppHueScope.of].
class AppHueScope extends StatelessWidget {
  /// Creates a scope in the colour [hue].
  const AppHueScope({
    required this.hue,
    required this.child,
    super.key,
    this.ground = AppGround.page,
    this.ring,
    this.disabledOpacity = 0.45,
  });

  /// The colour.
  final AppHue hue;

  /// What lies below the controls.
  final AppGround ground;

  /// Colour of the focus ring, by default the ink of the page.
  final Color? ring;

  /// How pale the buttons get that can do nothing.
  final double disabledOpacity;

  /// Everything that is drawn in [hue].
  final Widget child;

  /// The colour of the nearest scope, or the neutral one.
  static AppHue of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_HueScope>()?.styles.hue ??
      AppPalette.of(context).neutral;

  /// The looks of the buttons of the nearest scope.
  ///
  /// Needed only for the looks that no widget of Flutter stands for, such as
  /// [AppButtonStyles.softRound].
  static AppButtonStyles buttonsOf(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_HueScope>();
    if (scope != null) return scope.styles;
    final palette = AppPalette.of(context);
    return AppButtonStyles(
      palette: palette,
      hue: palette.neutral,
      scale: AppTextStyles.scaleOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final styles = AppButtonStyles(
      palette: AppPalette.of(context),
      hue: hue,
      scale: AppTextStyles.scaleOf(context),
      ground: ground,
      ring: ring,
      disabledOpacity: disabledOpacity,
      duration: AppMotion.of(context, AppMotion.fast),
    );
    return _HueScope(
      styles: styles,
      child: _ButtonTheme(styles: styles, child: child),
    );
  }
}

class _HueScope extends InheritedWidget {
  const _HueScope({required this.styles, required super.child});

  final AppButtonStyles styles;

  @override
  bool updateShouldNotify(_HueScope oldWidget) => oldWidget.styles != styles;
}

/// The theme with the buttons in [styles].
///
/// It stays the same one as long as it can. Another theme, even one that looks
/// the same, builds everything below it again and gives every scroll view there
/// a new position.
class _ButtonTheme extends StatefulWidget {
  const _ButtonTheme({required this.styles, required this.child});

  final AppButtonStyles styles;
  final Widget child;

  @override
  State<_ButtonTheme> createState() => _ButtonThemeState();
}

class _ButtonThemeState extends State<_ButtonTheme> {
  late ThemeData _theme;

  void _makeTheme() =>
      _theme = AppTheme.withButtons(Theme.of(context), widget.styles);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _makeTheme();
  }

  @override
  void didUpdateWidget(_ButtonTheme oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.styles != oldWidget.styles) _makeTheme();
  }

  @override
  Widget build(BuildContext context) =>
      Theme(data: _theme, child: widget.child);
}
