import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/line_geometry.dart';
import 'package:make_it_sound_natural/widgets/pen_stroke.dart';

/// Shows that the app reads the text in a field: a pen underlines one printed
/// line after the other, each in the colour of another style.
///
/// It begins with the first line in sight, starts again there after the last
/// one, and moves with the text when the field is scrolled. When macOS asks for
/// less motion, all lines are quietly underlined instead.
class ReadingUnderline extends StatelessWidget {
  /// Lets the pen read in [child].
  const ReadingUnderline({
    required this.isRunning,
    required this.text,
    required this.scroll,
    required this.style,
    required this.padding,
    required this.child,
    super.key,
  });

  /// Whether the pen reads. When it stops, its strokes fade.
  final bool isRunning;

  /// The text of the field.
  final TextEditingController text;

  /// Scrolls the field. The pen finds the field through it, and the lines in
  /// it, so the strokes always stand where the field prints its text.
  final ScrollController scroll;

  /// The style of the text in the field.
  final TextStyle style;

  /// Room around the text in the field. The strokes may reach into it.
  final EdgeInsetsGeometry padding;

  /// Contains the text field that uses [text], [scroll], and [style].
  final Widget child;

  static const Duration _leaving = Duration(milliseconds: 160);

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedSwitcher(
              transitionBuilder: AppMotion.fade,
              duration: Duration.zero,
              reverseDuration: AppMotion.of(context, _leaving),
              switchOutCurve: Curves.ease.flipped,
              child: isRunning
                  ? _Pen(
                      text: text,
                      scroll: scroll,
                      fontSize: style.fontSize ?? kDefaultFontSize,
                      room: padding.resolve(Directionality.of(context)),
                    )
                  : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _Pen extends StatefulWidget {
  const _Pen({
    required this.text,
    required this.scroll,
    required this.fontSize,
    required this.room,
  });

  final TextEditingController text;
  final ScrollController scroll;
  final double fontSize;

  /// How far the strokes may reach beyond the edges of the text.
  final EdgeInsets room;

  @override
  State<_Pen> createState() => _PenState();
}

class _PenState extends State<_Pen> with SingleTickerProviderStateMixin {
  late final Ticker _clock = createTicker(_onFrame);
  final _now = ValueNotifier<Duration>(Duration.zero);
  var _reader = _Reader();
  _PrintedText? _printed;

  /// The field that is moved by the scroll controller.
  RenderEditable? get _field {
    if (!widget.scroll.hasClients) return null;
    return widget.scroll.position.context.storageContext
        .findAncestorStateOfType<EditableTextState>()
        ?.renderEditable;
  }

  _PrintedText _textOf(RenderEditable field) {
    final printed = _printed;
    if (printed != null && printed.isIn(field)) return printed;
    return _printed = _PrintedText(field, widget.fontSize);
  }

  void _onFrame(Duration now) {
    if (_field case final field?) {
      _reader.goOn(now, _textOf(field).lines, field);
    }
    _now.value = now;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.isReduced(context)) {
      _clock.stop();
    } else if (!_clock.isActive) {
      _reader = _Reader();
      unawaited(_clock.start());
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _now.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: _PenPainter(this, [
          for (final tone in CorrectionVariantKind.values)
            palette.ofTone(tone).line,
        ]),
      ),
    );
  }
}

/// What a field prints, and the strokes of the pen under its lines.
class _PrintedText {
  _PrintedText(RenderEditable field, double fontSize)
    : _look = _lookOf(field),
      lines = lettersOfField(field, field.textScaler.scale(fontSize));

  final Object _look;

  /// The letters of every line, counted from the beginning of the text.
  final List<Rect> lines;

  // A long text has more lines than anybody will see.
  final _strokes = <int, Path>{};

  static Object _lookOf(RenderEditable field) => (
    field.text,
    field.textDirection,
    field.textScaler,
    field.size.width,
  );

  /// Whether [field] still prints this.
  bool isIn(RenderEditable field) => _lookOf(field) == _look;

  /// A nearly level stroke, at every line a bit different.
  Path strokeUnder(int line) => _strokes[line] ??= _draw(lines[line], line);

  static Path _draw(Rect letters, int line) => penStroke(
    penLevel(
      letters.left,
      letters.right,
      letters.bottom - 0.01 * letters.height,
      seed: line.toDouble(),
      lean: 1.4,
    ),
    3,
  );
}

/// Goes through the lines at a steady pace and starts again after the last one
/// in sight.
class _Reader {
  /// The pen begins a line before the one above has faded.
  static const Duration _pace = Duration(milliseconds: 440);

  /// When the pen began which line.
  final begun = <int, Duration>{};

  List<Rect>? _lines;
  Duration _nextTurn = Duration.zero;
  int _nextLine = 0;
  int _linesRead = 0;
  int _rests = 0;

  /// Does what is due until [now] in the [lines] of [field]. Other lines than
  /// before are read from the first one.
  void goOn(Duration now, List<Rect> lines, RenderEditable field) {
    if (!identical(lines, _lines)) {
      // The very first ones have been there from the start.
      if (_lines != null) _nextTurn = now;
      _lines = lines;
      _linesRead = 0;
      _rests = 0;
    }
    for (; _nextTurn <= now; _nextTurn += _pace) {
      _takeTurn(lines, field);
    }
    begun.removeWhere((_, start) => now - start >= _strokeTime);
  }

  void _takeTurn(List<Rect> lines, RenderEditable field) {
    if (_rests > 0) {
      _rests--;
      return;
    }
    bool isInSight(Rect letters) {
      final top = field.offset.pixels;
      return letters.center.dy > top &&
          letters.bottom < top + field.size.height + 4;
    }

    if (_linesRead == 0) _nextLine = lines.indexWhere(isInSight);
    if (_nextLine < 0) return;
    begun[_nextLine++] = _nextTurn;
    _linesRead++;
    if (_nextLine < lines.length && isInSight(lines[_nextLine])) return;
    // A short text is not read in a hurry.
    _rests = math.max(1, 4 - _linesRead);
    _linesRead = 0;
  }
}

/// Paints the strokes. It asks the field for its place at the last moment, so
/// they never lag behind when the text moves.
class _PenPainter extends CustomPainter {
  _PenPainter(this.pen, this.colors)
    : super(
        repaint: Listenable.merge([
          pen._now,
          pen.widget.scroll,
          pen.widget.text,
        ]),
      );

  final _PenState pen;

  /// Of the lines, one after the other.
  final List<Color> colors;

  static const _drawnShare = Interval(0, 0.3);
  static final _opacity = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 1, end: 0.35), weight: 30),
    TweenSequenceItem(tween: Tween(begin: 0.35, end: 0), weight: 40),
  ]);

  @override
  void paint(Canvas canvas, Size size) {
    final field = pen._field;
    if (field == null) return;
    final text = pen._textOf(field);
    final origin = field.localToGlobal(
      Offset.zero,
      ancestor: pen.context.findRenderObject(),
    );
    final top = field.offset.pixels;
    // What was scrolled up ends at the edge of the field.
    final sight = pen.widget.room
        .copyWith(top: 0)
        .inflateRect(Offset(0, top) & field.size);
    canvas
      ..translate(origin.dx, origin.dy - top)
      ..clipRect(sight);

    final isRtl = field.textDirection == TextDirection.rtl;
    for (final (index, line) in text.lines.indexed) {
      if (!line.overlaps(sight)) continue;
      var share = 1.0;
      var opacity = 0.5;
      if (pen._clock.isActive) {
        final begun = pen._reader.begun[index];
        if (begun == null) continue;
        final time =
            (pen._now.value - begun).inMicroseconds /
            _strokeTime.inMicroseconds;
        share = _drawnShare.transform(time);
        opacity = _opacity.transform(time);
      }
      final color = colors[index % colors.length];
      drawPenStroke(
        canvas,
        text.strokeUnder(index),
        Paint()..color = color.withValues(alpha: color.a * opacity),
        start: isRtl ? line.right : line.left,
        share: share,
      );
    }
  }

  @override
  bool shouldRepaint(_PenPainter oldDelegate) => true;
}

/// How long a stroke can be seen. First it is drawn, then it fades.
const Duration _strokeTime = Duration(milliseconds: 1496);
