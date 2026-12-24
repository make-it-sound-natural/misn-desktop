import 'package:flutter/widgets.dart';

/// Lets nothing in [child] move while [isStill] is set, as if macOS asked for
/// less motion.
class AppStill extends StatelessWidget {
  /// Creates the frame around [child].
  const AppStill({required this.isStill, required this.child, super.key});

  /// Whether every change is there at once.
  final bool isStill;

  /// What moves otherwise.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: media.copyWith(
        disableAnimations: media.disableAnimations || isStill,
      ),
      child: child,
    );
  }
}
