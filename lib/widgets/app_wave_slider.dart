import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/input_modality.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';

/// A slider whose track is a wave that grows with the value.
///
/// It goes from [min] to [max] in whole steps and takes its colour from the
/// nearest [AppHueScope]. The value stands beside the track, and below it a
/// sample of what the value does.
class AppWaveSlider extends StatefulWidget {
  /// Creates a slider.
  const AppWaveSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.semanticLabel,
    required this.format,
    required this.sampleBuilder,
    super.key,
    this.isLate = false,
  });

  /// The chosen value.
  final double value;

  /// The smallest value.
  final double min;

  /// The largest value.
  final double max;

  /// Called with every new value.
  final ValueChanged<double> onChanged;

  /// What the slider sets, for screen readers.
  final String semanticLabel;

  /// Writes a value with its unit.
  final String Function(double value) format;

  /// Builds the line below the slider for the value that is shown there right
  /// now. It has room for one line.
  final Widget Function(BuildContext context, double shown) sampleBuilder;

  /// Whether [onChanged] waits until the thumb is let go, for a value that
  /// would move the slider away from the pointer. The sample does not wait,
  /// and the keyboard changes the value at once.
  final bool isLate;

  @override
  State<AppWaveSlider> createState() => _AppWaveSliderState();
}

class _AppWaveSliderState extends State<AppWaveSlider> {
  final FocusNode _focusNode = FocusNode();
  bool _isFocused = false;

  /// The value that the parent knows. After a change it is ahead of the widget
  /// until the parent builds again, and more may happen before that.
  late double _told = widget.value;

  /// The value of a late slider while the pointer holds the thumb.
  double? _held;

  double get _shown => _held ?? _told;

  @override
  void didUpdateWidget(AppWaveSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    _told = widget.value;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _change(double value) {
    if (value == _told) return;
    setState(() => _told = value);
    widget.onChanged(value);
  }

  void _slide(double value) {
    if (widget.isLate) {
      setState(() => _held = value);
    } else {
      _change(value);
    }
  }

  void _letGo() {
    final held = _held;
    if (held == null) return;
    setState(() => _held = null);
    _change(held);
  }

  /// The next whole step above or below [value].
  double _next(double value, int direction) {
    final steps = value - widget.min;
    final next = direction > 0 ? steps.floor() + 1 : steps.ceil() - 1;
    return (widget.min + next).clamp(widget.min, widget.max);
  }

  void _step(int direction) => _change(_next(_told, direction));

  @override
  Widget build(BuildContext context) {
    final forward = Directionality.of(context) == TextDirection.rtl ? -1 : 1;
    final shown = _shown;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          slider: true,
          label: widget.semanticLabel,
          value: widget.format(shown),
          increasedValue: widget.format(_next(shown, 1)),
          decreasedValue: widget.format(_next(shown, -1)),
          onIncrease: () => _step(1),
          onDecrease: () => _step(-1),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.arrowUp): () => _step(1),
              const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                  _step(-1),
              const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                  _step(forward),
              const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                  _step(-forward),
              const SingleActivator(LogicalKeyboardKey.home): () =>
                  _change(widget.min),
              const SingleActivator(LogicalKeyboardKey.end): () =>
                  _change(widget.max),
            },
            child: Focus(
              focusNode: _focusNode,
              onFocusChange: (value) => setState(() => _isFocused = value),
              child: ExcludeSemantics(
                child: Row(
                  spacing: 20,
                  children: [
                    Expanded(
                      child: _WaveTrack(
                        value: shown,
                        min: widget.min,
                        max: widget.max,
                        hasRing: _isFocused && InputModality.isKeyboard,
                        onTouch: _focusNode.requestFocus,
                        onSlide: _slide,
                        onLetGo: _letGo,
                      ),
                    ),
                    ConstrainedBox(
                      constraints: const BoxConstraints(minWidth: 72),
                      child: Text(
                        widget.format(shown),
                        textAlign: TextAlign.end,
                        style: AppTextStyles.bodyOf(context).copyWith(
                          fontSize: 17 * AppTextStyles.scaleOf(context),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        // The room for the largest letters reaches up below the wave. Under
        // small ones it would look like a gap at the end of the row.
        SizedBox(
          height: 30,
          child: OverflowBox(
            alignment: AlignmentDirectional.bottomStart,
            minWidth: 0,
            minHeight: 0,
            maxHeight: 36,
            child: DefaultTextStyle.merge(
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: widget.sampleBuilder(context, shown),
            ),
          ),
        ),
      ],
    );
  }
}

/// The wave with the thumb on it. It turns places into values.
class _WaveTrack extends StatefulWidget {
  const _WaveTrack({
    required this.value,
    required this.min,
    required this.max,
    required this.hasRing,
    required this.onTouch,
    required this.onSlide,
    required this.onLetGo,
  });

  final double value;
  final double min;
  final double max;
  final bool hasRing;
  final VoidCallback onTouch;
  final ValueChanged<double> onSlide;
  final VoidCallback onLetGo;

  @override
  State<_WaveTrack> createState() => _WaveTrackState();
}

class _WaveTrackState extends State<_WaveTrack> {
  bool _isHovered = false;

  /// The pointer that holds the thumb.
  int? _pointer;

  /// How far the pointer is from the middle of the thumb it has taken.
  double _grip = 0;

  /// The value before the pointer came.
  double _before = 0;

  /// The place in the reading direction, whichever this is.
  double _along(PointerEvent event) =>
      Directionality.of(context) == TextDirection.rtl
      ? context.size!.width - event.localPosition.dx
      : event.localPosition.dx;

  double _valueAt(double place) {
    final length = context.size!.width - 2 * _WavePainter.thumb;
    final share = (place - _WavePainter.thumb) / length;
    final steps = widget.max - widget.min;
    return widget.min + (share * steps).round().clamp(0, steps);
  }

  void _onDown(PointerDownEvent event) {
    if (_pointer != null || event.buttons != kPrimaryButton) return;
    widget.onTouch();
    final share = (widget.value - widget.min) / (widget.max - widget.min);
    final length = context.size!.width - 2 * _WavePainter.thumb;
    final offset = _along(event) - _WavePainter.thumb - share * length;
    // Whoever takes the thumb at its edge does not move it by that.
    final hasTakenThumb = offset.abs() <= _WavePainter.thumb;
    setState(() {
      _pointer = event.pointer;
      _before = widget.value;
      _grip = hasTakenThumb ? offset : 0;
    });
    if (!hasTakenThumb) _slideTo(event);
  }

  void _slideTo(PointerEvent event) =>
      widget.onSlide(_valueAt(_along(event) - _grip));

  void _onMove(PointerMoveEvent event) {
    if (event.pointer == _pointer) _slideTo(event);
  }

  void _onUp(PointerUpEvent event) {
    if (event.pointer != _pointer) return;
    setState(() => _pointer = null);
    widget.onLetGo();
  }

  /// The movement was meant for something else, such as scrolling the page.
  void _giveUp() {
    if (_pointer == null) return;
    setState(() => _pointer = null);
    widget
      ..onSlide(_before)
      ..onLetGo();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final duration = AppMotion.of(context, AppMotion.fast);
    final hue = AppHueScope.of(context);
    final isMirrored = Directionality.of(context) == TextDirection.rtl;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Listener(
        onPointerDown: _onDown,
        onPointerMove: _onMove,
        onPointerUp: _onUp,
        onPointerCancel: (_) => _giveUp(),
        // Keeps the gesture for the slider, unless it goes up or down on a
        // page that scrolls.
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onHorizontalDragCancel: _giveUp,
          child: TweenAnimationBuilder<double>(
            tween: Tween(
              end: (widget.value - widget.min) / (widget.max - widget.min),
            ),
            duration: duration,
            curve: AppMotion.curve,
            builder: (context, share, _) => TweenAnimationBuilder<double>(
              tween: Tween(
                end: _pointer != null
                    ? 0.95
                    : _isHovered
                    ? 1.1
                    : 1,
              ),
              duration: duration,
              curve: Curves.ease,
              builder: (context, thumbScale, _) => CustomPaint(
                size: const Size(double.infinity, 56),
                painter: _WavePainter(
                  share: share,
                  thumbScale: thumbScale,
                  color: hue.solid,
                  restColor: palette.muteStrong,
                  ringColor: widget.hasRing ? palette.ink : null,
                  isMirrored: isMirrored,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  const _WavePainter({
    required this.share,
    required this.thumbScale,
    required this.color,
    required this.restColor,
    required this.ringColor,
    required this.isMirrored,
  });

  /// Radius of the thumb. Its middle can go so far to the ends of the track.
  static const double thumb = 15;

  /// Where the thumb is: 0 at the start, 1 at the end.
  final double share;
  final double thumbScale;
  final Color color;
  final Color restColor;
  final Color? ringColor;
  final bool isMirrored;

  @override
  void paint(Canvas canvas, Size size) {
    if (isMirrored) {
      canvas
        ..translate(size.width, 0)
        ..scale(-1, 1);
    }
    canvas.translate(thumb, size.height / 2);
    final length = size.width - 2 * thumb;
    final at = length * share;
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas
      ..drawPath(_wave(length, -12, at - 23), pen..color = color)
      ..drawPath(_wave(length, at + 23, length + 12), pen..color = restColor)
      ..drawCircle(Offset(at, 0), thumb * thumbScale, Paint()..color = color);
    if (ringColor case final ringColor?) {
      canvas.drawCircle(
        Offset(at, 0),
        thumb * thumbScale + 3 + AppRingShape.width / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = AppRingShape.width
          ..color = ringColor,
      );
    }
  }

  /// The part of the track between two places. It swings more and more on its
  /// way to the end.
  static Path _wave(double length, double from, double to) {
    final path = Path();
    if (to <= from) return path;
    double y(double x) =>
        -(3 + 18 * x / length) * math.sin(2 * math.pi * x / 46);
    path.moveTo(from, y(from));
    for (var x = from + 1.5; x < to; x += 1.5) {
      path.lineTo(x, y(x));
    }
    return path..lineTo(to, y(to));
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.share != share ||
      oldDelegate.thumbScale != thumbScale ||
      oldDelegate.color != color ||
      oldDelegate.restColor != restColor ||
      oldDelegate.ringColor != ringColor ||
      oldDelegate.isMirrored != isMirrored;
}
