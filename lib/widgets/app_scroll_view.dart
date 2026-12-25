import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// A [SingleChildScrollView] that always lets a bounce end smoothly.
///
/// On macOS the content can be pulled beyond its end and springs back. A
/// [SingleChildScrollView] that is laid out in the meantime puts it back at
/// once, and many parts of a page can cause that: a new text, or a control
/// below the pointer that stands in a [LayoutBuilder]. Use this one instead of
/// a [SingleChildScrollView].
class AppScrollView extends StatefulWidget {
  /// Creates a view that scrolls [child] up and down.
  const AppScrollView({
    required this.child,
    super.key,
    this.controller,
    this.padding,
  });

  /// Everything that scrolls.
  final Widget child;

  /// Moves the content, or is told where it is.
  final AppScrollController? controller;

  /// Room around the content. It scrolls as well.
  final EdgeInsetsGeometry? padding;

  @override
  State<AppScrollView> createState() => _AppScrollViewState();
}

class _AppScrollViewState extends State<AppScrollView> {
  AppScrollController? _own;

  @override
  void dispose() {
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    controller: widget.controller ?? (_own ??= AppScrollController()),
    padding: widget.padding,
    child: widget.child,
  );
}

/// The controller of an [AppScrollView].
class AppScrollController extends ScrollController {
  /// Creates a controller.
  AppScrollController({super.initialScrollOffset});

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => _AppScrollPosition(
    physics: physics,
    context: context,
    initialPixels: initialScrollOffset,
    keepScrollOffset: keepScrollOffset,
    oldPosition: oldPosition,
    debugLabel: debugLabel,
  );
}

class _AppScrollPosition extends ScrollPositionWithSingleContext {
  _AppScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  /// How far the user or a bounce has moved the content beyond its end, or,
  /// with a minus, beyond its top.
  double _stretch = 0;

  void _measure() => _stretch = hasContentDimensions && outOfRange
      ? pixels - clampDouble(pixels, minScrollExtent, maxScrollExtent)
      : 0;

  @override
  void notifyListeners() {
    _measure();
    super.notifyListeners();
  }

  /// The scroll view has just put its content back into its range. While the
  /// user pulls it, or while it springs back, it is beyond its end on purpose.
  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (activity is! IdleScrollActivity) {
      final isCutOff =
          _stretch > 0 && pixels == maxScrollExtent ||
          _stretch < 0 && pixels == minScrollExtent;
      if (isCutOff) correctBy(_stretch);
    }
    final isApplied = super.applyContentDimensions(
      minScrollExtent,
      maxScrollExtent,
    );
    _measure();
    return isApplied;
  }
}
