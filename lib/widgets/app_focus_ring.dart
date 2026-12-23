import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';

/// The ring that shows which control the keyboard is on.
class AppFocusRing extends StatelessWidget {
  /// Draws the ring around [child] as long as it [isShown].
  const AppFocusRing({
    required this.isShown,
    super.key,
    this.radius,
    this.gap = AppRingShape.usualGap,
    this.child,
  });

  /// Whether there is a ring now.
  final bool isShown;

  /// Radius of the corners of the control, or null for round ends.
  final double? radius;

  /// Space between the control and the ring.
  final double gap;

  /// The control.
  final Widget? child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: ShapeDecoration(
      shape: AppRingShape(
        radius: radius,
        gap: gap,
        side: isShown
            ? BorderSide(
                color: AppPalette.of(context).ink,
                width: AppRingShape.width,
              )
            : BorderSide.none,
      ),
    ),
    child: child,
  );
}
