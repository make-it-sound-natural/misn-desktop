import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_fonts.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';

/// What lies below a button. It decides how a soft button stands out.
enum AppGround {
  /// The page of the app.
  page,

  /// A panel above the page, for example a dialog that asks before something
  /// is deleted. In the dark it is lighter than the page.
  raised,

  /// The page of a settings section or a dialog that belongs to one: soft
  /// buttons are filled with the field colour of the hue.
  section,

  /// The field colour of the hue itself.
  tint,

  /// A field that is deeper than the field colour of the hue, for example the
  /// card whose text stands in the other app. What lies on it is lighter.
  deep,
}

typedef _Look = ({Color fill, Color hoverFill, Color ink, Color hoverInk});

/// The looks of the three kinds of buttons, for one [hue] on one [ground].
///
/// The theme of the app and `AppHueScope` hand them to [FilledButton],
/// [OutlinedButton], [TextButton], and [IconButton], so a screen uses these
/// widgets as they are.
@immutable
class AppButtonStyles {
  /// Creates the looks for [hue].
  const AppButtonStyles({
    required this.palette,
    required this.hue,
    required this.scale,
    this.ground = AppGround.page,
    this.ring,
    this.disabledOpacity = 0.45,
    this.duration = AppMotion.fast,
  });

  /// Colours of the current theme.
  final AppPalette palette;

  /// Colour of the buttons.
  final AppHue hue;

  /// Chosen menu font size compared with the default one.
  final double scale;

  /// What lies below the buttons.
  final AppGround ground;

  /// Colour of the focus ring, by default the ink of the page.
  final Color? ring;

  /// How pale a button gets that can do nothing. 1 suits buttons that wait
  /// only for a moment, together with everything around them.
  final double disabledOpacity;

  /// How long the words take to change their look.
  final Duration duration;

  /// The main action: a [FilledButton].
  ButtonStyle get solid => _style(_solidLook);

  /// An ordinary action: an [OutlinedButton].
  ButtonStyle get soft => _style(_softLook);

  /// A quiet action: a [TextButton].
  ButtonStyle get bare => _style(_bareLook, padding: 12);

  /// A quiet action with nothing but an icon: an [IconButton].
  ButtonStyle get round => _round(bare);

  /// An [IconButton] as visible as a [soft] button.
  ButtonStyle get softRound => _round(soft);

  /// [round] for an action that deletes: it warns under the pointer.
  ButtonStyle get riskyRound => _round(_style(_riskyLook));

  /// Side of a round button.
  double get roundSize => roundSizeAt(scale);

  /// [roundSize] at a [scale] of the text.
  static double roundSizeAt(double scale) => 22 + 14 * scale;

  @override
  bool operator ==(Object other) =>
      other is AppButtonStyles &&
      other.palette == palette &&
      other.hue == hue &&
      other.scale == scale &&
      other.ground == ground &&
      other.ring == ring &&
      other.disabledOpacity == disabledOpacity &&
      other.duration == duration;

  @override
  int get hashCode =>
      Object.hash(palette, hue, scale, ground, ring, disabledOpacity, duration);

  bool get _isTint => ground == AppGround.tint || ground == AppGround.deep;

  _Look get _solidLook => (
    fill: hue.solid,
    hoverFill: Color.lerp(hue.solid, palette.ink, 0.14)!,
    ink: hue.onSolid,
    hoverInk: hue.onSolid,
  );

  _Look get _softLook {
    final solid = hue.solid;
    return switch (ground) {
      AppGround.raised when palette.isDark => (
        fill: palette.muteStrong,
        hoverFill: palette.grey,
        ink: palette.ink,
        hoverInk: palette.page,
      ),
      AppGround.page || AppGround.raised => (
        fill: palette.mute,
        hoverFill: palette.muteStrong,
        ink: palette.ink,
        hoverInk: palette.ink,
      ),
      AppGround.section => (
        fill: hue.field,
        hoverFill: Color.lerp(hue.field, solid, 0.16)!,
        ink: hue.ink,
        hoverInk: hue.ink,
      ),
      AppGround.tint => (
        fill: solid.withValues(alpha: palette.isDark ? 0.3 : 0.14),
        hoverFill: solid.withValues(alpha: palette.isDark ? 0.46 : 0.26),
        ink: hue.ink,
        hoverInk: hue.ink,
      ),
      AppGround.deep => (
        fill: hue.field,
        hoverFill: Color.lerp(hue.field, solid, 0.08)!,
        ink: hue.ink,
        hoverInk: hue.ink,
      ),
    };
  }

  _Look get _bareLook => (
    fill: hue.solid.withValues(alpha: 0),
    hoverFill: _isTint ? hue.solid.withValues(alpha: 0.14) : palette.muteStrong,
    ink: _isTint ? hue.ink : palette.dim,
    hoverInk: _isTint ? hue.ink : palette.ink,
  );

  _Look get _riskyLook => (
    fill: palette.bad.withValues(alpha: 0),
    hoverFill: palette.bad.withValues(alpha: 0.14),
    ink: palette.dim,
    hoverInk: palette.bad,
  );

  /// Every fill with the words that stand on it, for the test of the contrast.
  @visibleForTesting
  List<(String kind, Color fill, Color words)> get debugPairs => [
    for (final (kind, look) in [
      ('solid', _solidLook),
      ('soft', _softLook),
      ('bare', _bareLook),
      ('risky', _riskyLook),
    ]) ...[
      (kind, look.fill, look.ink),
      ('$kind under the pointer', look.hoverFill, look.hoverInk),
    ],
  ];

  ButtonStyle _round(ButtonStyle style) => style.copyWith(
    fixedSize: WidgetStatePropertyAll(Size.square(roundSize)),
    minimumSize: const WidgetStatePropertyAll(Size.zero),
    padding: const WidgetStatePropertyAll(EdgeInsets.zero),
  );

  ButtonStyle _style(_Look look, {double padding = 18}) {
    final words = WidgetStateProperty.resolveWith<Color?>(
      (states) => _isActive(states) ? look.hoverInk : look.ink,
    );
    return ButtonStyle(
      animationDuration: duration,
      backgroundBuilder: (context, states, child) => _ButtonFill(
        states: states,
        fill: look.fill,
        hover: look.hoverFill,
        disabledOpacity: disabledOpacity,
        child: child,
      ),
      backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
      shadowColor: const WidgetStatePropertyAll(Colors.transparent),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      splashFactory: NoSplash.splashFactory,
      elevation: const WidgetStatePropertyAll(0),
      foregroundColor: words,
      iconColor: words,
      iconSize: const WidgetStatePropertyAll(18),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: AppFonts.family,
          fontFamilyFallback: AppFonts.fallback,
          fontSize: 13.5 * scale,
          fontWeight: FontWeight.w500,
          height: 1.35,
          letterSpacing: 0,
          leadingDistribution: TextLeadingDistribution.even,
        ),
      ),
      minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
      padding: WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: padding, vertical: 7),
      ),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.standard,
      mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.basic),
      shape: const WidgetStatePropertyAll(AppRingShape()),
      side: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.focused) && InputModality.isKeyboard
            ? BorderSide(
                color: ring ?? palette.ink,
                width: AppRingShape.width,
              )
            : BorderSide.none,
      ),
    );
  }

  static bool _isActive(Set<WidgetState> states) =>
      states.contains(WidgetState.hovered) ||
      states.contains(WidgetState.pressed);
}

/// The visible part of a button. It gets darker under the pointer, smaller
/// while it is pressed, and paler when it can do nothing.
class _ButtonFill extends StatelessWidget {
  const _ButtonFill({
    required this.states,
    required this.fill,
    required this.hover,
    required this.disabledOpacity,
    required this.child,
  });

  final Set<WidgetState> states;
  final Color fill;
  final Color hover;
  final double disabledOpacity;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final duration = AppMotion.of(context, AppMotion.fast);
    final isDisabled = states.contains(WidgetState.disabled);
    return AppPressScale(
      isPressed: states.contains(WidgetState.pressed),
      child: AnimatedOpacity(
        opacity: isDisabled ? disabledOpacity : 1,
        duration: duration,
        child: AnimatedContainer(
          duration: duration,
          decoration: ShapeDecoration(
            color: !isDisabled && AppButtonStyles._isActive(states)
                ? hover
                : fill,
            shape: const StadiumBorder(),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Makes the visible part of a button a little smaller while it is pressed.
/// The place that takes the pointer keeps its size.
class AppPressScale extends StatelessWidget {
  /// Shows [child], smaller while [isPressed].
  const AppPressScale({
    required this.isPressed,
    required this.child,
    super.key,
  });

  /// Whether the button is pressed right now.
  final bool isPressed;

  /// The visible part of the button.
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: isPressed ? 0.96 : 1,
    duration: AppMotion.of(context, AppMotion.fast),
    child: child,
  );
}

/// The outline of a control with rounded ends, and the ring around it that
/// shows the keyboard focus.
///
/// The outer path is larger than the control. A button cuts off everything
/// beyond this path, and the ring has to stay visible.
@immutable
class AppRingShape extends OutlinedBorder {
  /// Creates the outline. Without a [radius] the ends are round.
  const AppRingShape({super.side, this.radius, this.gap = usualGap});

  /// Radius of the corners, or null for round ends.
  final double? radius;

  /// Space between the control and the ring.
  final double gap;

  /// The [gap] of a control that has room around it.
  static const double usualGap = 2;

  /// Width of the ring.
  static const double width = 3;

  RRect _outline(Rect rect, [double by = 0]) => RRect.fromRectAndRadius(
    rect.inflate(by),
    Radius.circular((radius ?? rect.shortestSide / 2) + by),
  );

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_outline(rect));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRRect(_outline(rect, gap + width + 1));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (side.style == BorderStyle.none || side.width == 0) return;
    canvas.drawRRect(
      _outline(rect, gap + side.width / 2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = side.width
        ..color = side.color,
    );
  }

  @override
  AppRingShape copyWith({BorderSide? side, double? radius}) => AppRingShape(
    side: side ?? this.side,
    radius: radius ?? this.radius,
    gap: gap,
  );

  @override
  AppRingShape scale(double t) => AppRingShape(
    side: side.scale(t),
    radius: radius == null ? null : radius! * t,
    gap: gap * t,
  );

  @override
  bool operator ==(Object other) =>
      other is AppRingShape &&
      other.side == side &&
      other.radius == radius &&
      other.gap == gap;

  @override
  int get hashCode => Object.hash(side, radius, gap);
}
