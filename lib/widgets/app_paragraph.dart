import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A text that may need several lines and never ends with one short word on a
/// line of its own: the lines before it give a word away.
///
/// It is a [Text], so tests and screen readers find the words as usual.
class AppParagraph extends Text {
  /// Creates a paragraph of [data].
  const AppParagraph(super.data, {super.key, super.style, super.textAlign})
    : _lead = '',
      leadStyle = null;

  /// Creates a paragraph that begins with [lead] in a style of its own and goes
  /// on with [rest].
  const AppParagraph.led(
    String lead,
    String rest, {
    required this.leadStyle,
    super.key,
    super.style,
    super.textAlign,
  }) : _lead = lead,
       super('$lead$rest');

  final String _lead;

  /// What is different about the beginning.
  final TextStyle? leadStyle;

  @override
  Widget build(BuildContext context) {
    final around = DefaultTextStyle.of(context);
    return _Lines(
      label: data!,
      text: ParagraphText(
        _joined(data!),
        around.style.merge(style),
        leadEnd: _joined(_lead).length,
        leadStyle: leadStyle,
      ),
      textAlign: textAlign ?? around.textAlign ?? TextAlign.start,
    );
  }

  /// An address may break after every slash, but not behind `https://`. An
  /// invisible sign holds the two parts together there.
  static String _joined(String text) => text.replaceAll('://', '://\u2060');
}

/// The letters of a paragraph and their look.
@visibleForTesting
@immutable
class ParagraphText {
  /// Creates a [text] whose first letters, up to [leadEnd], have the
  /// [leadStyle].
  const ParagraphText(
    this.text,
    this.style, {
    this.leadEnd = 0,
    this.leadStyle,
  });

  /// All letters.
  final String text;

  /// The look of the text.
  final TextStyle style;

  /// Where the beginning with its own look ends.
  final int leadEnd;

  /// What is different about the beginning.
  final TextStyle? leadStyle;

  /// What a [TextPainter] draws.
  TextSpan get span => leadEnd == 0
      ? TextSpan(text: text, style: style)
      : TextSpan(
          style: style,
          children: [
            TextSpan(text: text.substring(0, leadEnd), style: leadStyle),
            TextSpan(text: text.substring(leadEnd)),
          ],
        );

  /// The same text with a new line at each of the [starts]. A line break takes
  /// the place of the space in front of it, if there is one.
  ParagraphText brokenAt(List<int> starts) {
    var broken = text;
    var end = leadEnd;
    for (final start in starts.reversed) {
      final isSpace = broken[start - 1] == ' ';
      broken = broken.replaceRange(isSpace ? start - 1 : start, start, '\n');
      if (!isSpace && start < end) end++;
    }
    return ParagraphText(broken, style, leadEnd: end, leadStyle: leadStyle);
  }

  @override
  bool operator ==(Object other) =>
      other is ParagraphText &&
      other.text == text &&
      other.style == style &&
      other.leadEnd == leadEnd &&
      other.leadStyle == leadStyle;

  @override
  int get hashCode => Object.hash(text, style, leadEnd, leadStyle);
}

/// How many lines at the end of a text may change for its last word.
const int _flexibleLines = 4;

/// What always stays on one line: a word, a part of a word with hyphens, or a
/// part of an address.
final RegExp _part = RegExp(
  r'[^ ]+?(?=$| |(?<=[\p{L}\p{N}]-)\p{L}|(?<=[^:/]/)\p{L})',
  unicode: true,
);

/// Where the last lines of the text of [painter] have to start so that the
/// very last one is not a single short word, or null when they may start where
/// they do.
///
/// The free room is shared out evenly between these lines. The room behind the
/// last word does not count.
@visibleForTesting
List<int>? evenBreaks(TextPainter painter, double width) {
  final text = painter.plainText;
  painter.layout(maxWidth: width);
  final starts = _lastLines(painter, text.length);
  if (starts.length < 2) return null;
  final parts = _part.allMatches(text, starts.first).toList();
  if (parts.last.start != starts.last) return null;
  if (painter.computeLineMetrics().last.width >= width / 3) return null;
  // A language without spaces, or a word that is longer than a line.
  final partStarts = {for (final part in parts) part.start};
  if (!partStarts.containsAll(starts)) return null;

  // In one long line every part has its place, so any two of them say how long
  // a line between them would be.
  painter.layout();
  double restOf(int first, int last) {
    final boxes = painter.getBoxesForSelection(
      TextSelection(
        baseOffset: parts[first].start,
        extentOffset: parts[last].end,
      ),
    );
    return boxes.fold(width, (rest, box) => rest - (box.right - box.left));
  }

  // The best way to go on from every part, found from the end backwards.
  final last = parts.length - 1;
  final best = <int, ({double cost, int? next})>{};
  for (var first = last - 1; first >= 0; first--) {
    if (restOf(first, last) > 0) best[first] = (cost: 0, next: null);
    for (var end = first; end < last - 1; end++) {
      final rest = restOf(first, end);
      if (rest <= 0) break;
      final after = best[end + 1];
      if (after == null) continue;
      final cost = rest * rest + after.cost;
      if (cost < (best[first]?.cost ?? double.infinity)) {
        best[first] = (cost: cost, next: end + 1);
      }
    }
  }
  if (best[0] == null) return null;
  return [
    for (var part = best[0]!.next; part != null; part = best[part]!.next)
      parts[part].start,
  ];
}

/// Where the last lines of a text of this [length] start.
List<int> _lastLines(TextPainter painter, int length) {
  final starts = <int>[];
  var end = length;
  while (end > 0 && starts.length < _flexibleLines) {
    end = painter.getLineBoundary(TextPosition(offset: end - 1)).start;
    starts.insert(0, end);
  }
  return starts;
}

class _Lines extends LeafRenderObjectWidget {
  const _Lines({
    required this.label,
    required this.text,
    required this.textAlign,
  });

  final String label;
  final ParagraphText text;
  final TextAlign textAlign;

  TextPainter _painterFor(BuildContext context) => TextPainter(
    text: text.span,
    textAlign: textAlign,
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
  );

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderLines(label, text, _painterFor(context));

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderLines).update(label, text, _painterFor(context));
}

class _RenderLines extends RenderBox with RelayoutWhenSystemFontsChangeMixin {
  _RenderLines(this._label, this._text, this._measure)
    : _painter = _copyOf(_measure);

  /// What screen readers say.
  String _label;

  ParagraphText _text;

  /// Breaks the text as usual. It answers every question about sizes.
  TextPainter _measure;

  /// Draws the text, in which some spaces may have become line breaks.
  TextPainter _painter;

  static TextPainter _copyOf(TextPainter painter) => TextPainter(
    text: painter.text,
    textAlign: painter.textAlign,
    textDirection: painter.textDirection,
    textScaler: painter.textScaler,
    locale: painter.locale,
  );

  void update(String label, ParagraphText text, TextPainter measure) {
    if (text == _text &&
        measure.textAlign == _measure.textAlign &&
        measure.textDirection == _measure.textDirection &&
        measure.textScaler == _measure.textScaler &&
        measure.locale == _measure.locale) {
      measure.dispose();
      return;
    }
    _measure.dispose();
    _painter.dispose();
    _label = label;
    _text = text;
    _measure = measure;
    _painter = _copyOf(measure);
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final starts = evenBreaks(_measure, width);
    _painter
      ..text = _text.brokenAt(starts ?? const []).span
      ..layout(
        minWidth: starts == null ? constraints.minWidth : width,
        maxWidth: width,
      );
    size = constraints.constrain(_painter.size);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(
    (_measure..layout(
          minWidth: constraints.minWidth,
          maxWidth: constraints.maxWidth,
        ))
        .size,
  );

  @override
  double computeMinIntrinsicWidth(double height) =>
      (_measure..layout()).minIntrinsicWidth;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      (_measure..layout()).maxIntrinsicWidth;

  @override
  double computeMinIntrinsicHeight(double width) =>
      (_measure..layout(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  double computeDistanceToActualBaseline(TextBaseline baseline) =>
      _painter.computeDistanceToActualBaseline(baseline);

  @override
  double computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => (_measure..layout(maxWidth: constraints.maxWidth))
      .computeDistanceToActualBaseline(baseline);

  @override
  void systemFontsDidChange() {
    super.systemFontsDidChange();
    _measure.markNeedsLayout();
    _painter.markNeedsLayout();
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void paint(PaintingContext context, Offset offset) =>
      _painter.paint(context.canvas, offset);

  @override
  void describeSemanticsConfiguration(SemanticsConfiguration config) {
    super.describeSemanticsConfiguration(config);
    config
      ..label = _label
      ..textDirection = _measure.textDirection;
  }

  @override
  void dispose() {
    _measure.dispose();
    _painter.dispose();
    super.dispose();
  }
}
