import 'package:flutter/widgets.dart';
import 'package:make_it_sound_natural/widgets/sliding_value.dart';

/// Builds a part of the screen that waits a moment before it comes or goes,
/// such as a hint for a pointer that rests.
///
/// It gets a share of 1 when it is there and of 0 when it is not. An implicit
/// animation whose curve begins with a pause cannot do that: turned back during
/// the pause, it counts the pause as movement, and what nobody should have seen
/// flashes.
class DelayedShare extends StatefulWidget {
  /// Hands the share to [builder] and starts at one of its ends.
  const DelayedShare({
    required this.isOn,
    required this.delay,
    required this.duration,
    required this.builder,
    super.key,
    this.curve = Curves.ease,
    this.child,
  });

  /// Whether the share goes to 1, or to 0.
  final bool isOn;

  /// How long it waits when [isOn] has got its present value.
  final Duration delay;

  /// How long it moves after that.
  final Duration duration;

  /// How it moves.
  final Curve curve;

  /// Shows the part as far as it is there.
  final ValueWidgetBuilder<double> builder;

  /// What does not hang on the share.
  final Widget? child;

  @override
  State<DelayedShare> createState() => _DelayedShareState();
}

class _DelayedShareState extends State<DelayedShare>
    with SingleTickerProviderStateMixin {
  late final _share = SlidingValue(
    widget.isOn ? 1 : 0,
    vsync: this,
    curve: widget.curve,
  );

  @override
  void didUpdateWidget(DelayedShare oldWidget) {
    super.didUpdateWidget(oldWidget);
    _share.slideTo(
      widget.isOn ? 1 : 0,
      delay: widget.delay,
      duration: widget.duration,
    );
  }

  @override
  void dispose() {
    _share.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _share,
    builder: widget.builder,
    child: widget.child,
  );
}
