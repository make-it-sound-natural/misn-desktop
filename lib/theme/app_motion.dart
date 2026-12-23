import 'package:flutter/widgets.dart';

/// How long the parts of the app move, and how they come to rest.
abstract final class AppMotion {
  /// A colour under the pointer, a pressed button.
  static const Duration fast = Duration(milliseconds: 120);

  /// Something slides to another place or changes its size.
  static const Duration move = Duration(milliseconds: 240);

  /// Something comes or goes, and what stands below it makes room.
  static const Duration fold = Duration(milliseconds: 200);

  /// Quick start, soft end.
  static const Curve curve = Cubic(0.3, 0.7, 0.2, 1);

  /// Whether macOS asks for less motion.
  static bool isReduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context);

  /// [duration], or no time at all when macOS asks for less motion.
  static Duration of(BuildContext context, Duration duration) =>
      isReduced(context) ? Duration.zero : duration;
}
