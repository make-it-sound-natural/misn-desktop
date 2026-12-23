import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

/// The box around a text field of a dialog.
///
/// It notices when the pointer or the focus is in it, and [AppFieldFrameLook]
/// shows that.
class AppFieldFrame extends StatefulWidget {
  /// Creates a box around [child], which contains one text field.
  const AppFieldFrame({
    required this.child,
    super.key,
    this.radius = 20,
    this.isEnabled = true,
    this.isWrong = false,
    this.showsPointer = false,
  });

  /// The text field.
  final Widget child;

  /// Radius of the corners.
  final double radius;

  /// Whether the field can be used. Otherwise the box is grey.
  final bool isEnabled;

  /// Whether something is wrong with the content. Then the box is red.
  final bool isWrong;

  /// Whether the box gets a little darker under the pointer.
  final bool showsPointer;

  @override
  State<AppFieldFrame> createState() => _AppFieldFrameState();
}

class _AppFieldFrameState extends State<AppFieldFrame> {
  bool _isHovered = false;
  bool _hasFocus = false;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: (value) => setState(() => _hasFocus = value),
      child: MouseRegion(
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: AppFieldFrameLook(
          radius: widget.radius,
          isEnabled: widget.isEnabled,
          isWrong: widget.isWrong,
          isHovered: _isHovered && widget.showsPointer,
          hasFocus: _hasFocus,
          child: widget.child,
        ),
      ),
    );
  }
}

/// The look of a field of a dialog, for a control that knows by itself what the
/// pointer and the focus do.
///
/// It has the field colour of the place. A frame shows where somebody types or
/// chooses, or that something is wrong. The frame lies over the edge of the
/// box, so nothing moves when it appears.
class AppFieldFrameLook extends StatelessWidget {
  /// Creates the box around [child].
  const AppFieldFrameLook({
    required this.radius,
    required this.isEnabled,
    required this.isHovered,
    required this.hasFocus,
    required this.child,
    super.key,
    this.isWrong = false,
  });

  /// Radius of the corners.
  final double radius;

  /// Whether the field can be used. Otherwise the box is grey.
  final bool isEnabled;

  /// Whether something is wrong with the content. Then the box is red.
  final bool isWrong;

  /// Whether the box is a little darker. The frame says enough, so this does
  /// not show together with the focus.
  final bool isHovered;

  /// Whether the frame is there.
  final bool hasFocus;

  /// What stands in the box.
  final Widget child;

  Color _fillOf(AppPalette palette, AppHue hue) {
    if (!isEnabled) return Color.lerp(palette.raised, palette.grey, 0.15)!;
    return isHovered && !hasFocus
        ? Color.lerp(hue.field, hue.solid, 0.07)!
        : hue.field;
  }

  BorderSide _frameOf(AppPalette palette, AppHue hue) {
    final color = isWrong ? palette.bad : hue.solid;
    if (hasFocus) return BorderSide(color: color, width: 3);
    if (isWrong) return BorderSide(color: color, width: 2);
    return BorderSide(color: color.withValues(alpha: 0), width: 0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final hue = isWrong
        ? palette.onRaised(palette.red)
        : AppHueScope.of(context);
    final corners = BorderRadius.circular(radius);
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.fast),
      curve: Curves.ease,
      decoration: BoxDecoration(
        color: _fillOf(palette, hue),
        borderRadius: corners,
      ),
      foregroundDecoration: BoxDecoration(
        border: Border.fromBorderSide(_frameOf(palette, hue)),
        borderRadius: corners,
      ),
      child: child,
    );
  }
}
