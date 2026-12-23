import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';

/// Room for the parts of a screen that belong together. They stand on the page
/// itself, without a frame.
class AppPanel extends StatelessWidget {
  /// Creates a standard app panel.
  const AppPanel({
    required this.child,
    super.key,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
  });

  /// Panel content.
  final Widget child;

  /// Inner padding.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(padding: padding, child: child);
}
