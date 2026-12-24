import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_mark.dart';
import 'package:make_it_sound_natural/widgets/app_mark_theme.dart';

/// The mark as a small sign of a state: a check goes on, an access is granted,
/// something is missing.
///
/// The words beside it say the same, so screen readers pass over it.
class AppStateSign extends StatefulWidget {
  /// Creates a sign that shows [pose].
  const AppStateSign({
    required this.pose,
    super.key,
    this.hue,
    this.size = 48,
  });

  /// What it shows. A change moves it there.
  final AppMarkPose pose;

  /// Colour of a success, by default the one of the nearest scope. With the
  /// pink hue an error is pink too, because something is missing.
  final AppHue? hue;

  /// Width and height.
  final double size;

  @override
  State<AppStateSign> createState() => _AppStateSignState();
}

class _AppStateSignState extends State<AppStateSign> {
  static const Duration _recolor = Duration(milliseconds: 140);

  /// The last pose in one colour. The mark keeps this colour while it turns
  /// back into the logo.
  late AppMarkPose _tintedPose = widget.pose;

  /// Whether one colour turns into another. From the colours of the logo the
  /// mark finds the way itself.
  bool _changesTint = false;

  @override
  void didUpdateWidget(AppStateSign oldWidget) {
    super.didUpdateWidget(oldWidget);
    _changesTint = oldWidget.pose.isTinted && widget.pose.isTinted;
    if (widget.pose.isTinted) _tintedPose = widget.pose;
  }

  @override
  Widget build(BuildContext context) {
    final tint = AppMarkTheme.tintOf(
      context,
      pose: _tintedPose,
      hue: widget.hue ?? AppHueScope.of(context),
    );
    return ExcludeSemantics(
      child: TweenAnimationBuilder(
        tween: ColorTween(end: tint),
        duration: _changesTint
            ? AppMotion.of(context, _recolor)
            : Duration.zero,
        builder: (context, color, _) => AppMark(
          pose: widget.pose,
          colors: AppMarkTheme.colorsOf(context, tint: color),
          size: widget.size,
        ),
      ),
    );
  }
}
