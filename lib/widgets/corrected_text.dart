import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/marked_text.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/correction_marks.dart';

/// A rewritten text with its corrections marked, the way an editor does it on
/// paper.
///
/// Removed words are struck out with a pen and stand before the words that
/// replaced them, added words stand on a field of colour. Selecting and copying
/// takes only the rewritten text. A text that hardly shares a word with its
/// source is shown without marks.
///
/// The text scrolls when it does not fit.
class CorrectedText extends StatefulWidget {
  /// Creates the marked text of [corrections].
  const CorrectedText({
    required this.corrections,
    required this.style,
    required this.hue,
    this.isShown = true,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.note,
    super.key,
  });

  /// What to show.
  final TextCorrections corrections;

  /// Of the words that stayed.
  final TextStyle style;

  /// Colours of the added words.
  final AppHue hue;

  /// Whether the text can be seen. Whenever it appears, and when it gets other
  /// [corrections], the pen strikes out one word after the other.
  final bool isShown;

  /// Scrolls the text.
  final ScrollController? controller;

  /// Room around the text, which scrolls with it. Fields and strokes reach a
  /// little beyond the words and are cut off where there is none.
  final EdgeInsetsGeometry padding;

  /// A line above the text, for example why no word is marked. It is not
  /// copied with the text.
  final String? note;

  @override
  State<CorrectedText> createState() => _CorrectedTextState();
}

class _CorrectedTextState extends State<CorrectedText>
    with SingleTickerProviderStateMixin {
  late MarkedText _text = MarkedText.of(widget.corrections);
  late final _RewrittenOnly _selection = _RewrittenOnly(() => _text);
  late final AnimationController _drawing = AnimationController(
    vsync: this,
    duration: CorrectionMarks.drawingTime,
  );
  // There is nothing to do here with the keyboard, so Tab goes on.
  final FocusNode _focus = FocusNode(skipTraversal: true);
  bool _hasBegun = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasBegun) return;
    _hasBegun = true;
    _draw();
  }

  @override
  void didUpdateWidget(CorrectedText old) {
    super.didUpdateWidget(old);
    final before = _text;
    if (!identical(widget.corrections, old.corrections)) {
      _text = MarkedText.of(widget.corrections);
    }
    if (widget.isShown != old.isShown || _text != before) _draw();
  }

  /// Draws the strokes one after the other. All of them are there at once when
  /// nobody can see it, and when macOS asks for less motion.
  void _draw() {
    if (widget.isShown && !AppMotion.isReduced(context)) {
      unawaited(_drawing.forward(from: 0));
    } else {
      _drawing.value = 1;
    }
  }

  @override
  void dispose() {
    _drawing.dispose();
    _selection.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The selection goes when the user clicks somewhere else. The menu with
    // "Copy" belongs to the same region.
    return TextFieldTapRegion(
      onTapOutside: (_) => _focus.unfocus(),
      child: SelectionArea(
        focusNode: _focus,
        child: SingleChildScrollView(
          controller: widget.controller,
          padding: widget.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.note case final note?)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: SelectionContainer.disabled(
                    child: Text(
                      note,
                      style: AppTextStyles.smallOf(
                        context,
                      ).copyWith(height: 1.4, color: widget.hue.ink),
                    ),
                  ),
                ),
              SelectionContainer(
                delegate: _selection,
                child: _MarkedParagraph(
                  text: _text,
                  style: widget.style,
                  hue: widget.hue,
                  drawing: _drawing,
                  selection: _selection,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Leaves the removed words out of what is copied.
class _RewrittenOnly extends StaticSelectionContainerDelegate {
  _RewrittenOnly(this._text);

  final ValueGetter<MarkedText> _text;

  @override
  SelectedContent? getSelectedContent() {
    final range = getSelection();
    if (range == null) return null;
    final text = _text().rewritten(
      TextSelection(
        baseOffset: range.startOffset,
        extentOffset: range.endOffset,
      ),
    );
    return text.isEmpty ? null : SelectedContent(plainText: text);
  }
}

class _MarkedParagraph extends StatelessWidget {
  const _MarkedParagraph({
    required this.text,
    required this.style,
    required this.hue,
    required this.drawing,
    required this.selection,
  });

  final MarkedText text;
  final TextStyle style;
  final AppHue hue;
  final Animation<double> drawing;
  final SelectionHandler selection;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final style = DefaultTextStyle.of(context).style.merge(this.style);
    final fontSize = style.fontSize ?? kDefaultFontSize;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = text.direction;
    TextStyle? styleOf(MarkedKind kind) => switch (kind) {
      MarkedKind.kept || MarkedKind.gap => null,
      MarkedKind.removed => TextStyle(color: palette.dim),
      MarkedKind.added => TextStyle(
        color: hue.ink,
        fontWeight: FontWeight.w500,
      ),
      // A space of the font is 0.245 wide and has to become 0.1.
      MarkedKind.edge => TextStyle(fontSize: fontSize * 0.1 / 0.245),
    };

    return Semantics(
      label: text.rewritten(),
      textDirection: direction,
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: SystemMouseCursors.text,
          child: AnimatedBuilder(
            animation: drawing,
            builder: (context, child) => CorrectionMarks(
              text: text,
              fontSize: scaler.scale(fontSize),
              drawn: drawing.value,
              selection: selection,
              colors: (
                field: hue.solid.withValues(alpha: 0.15),
                selection: hue.solid.withValues(alpha: 0.26),
                pen: palette.ring.first,
              ),
              child: child! as RichText,
            ),
            child: RichText(
              text: TextSpan(
                style: style,
                children: [
                  for (final piece in text.pieces)
                    TextSpan(text: piece.text, style: styleOf(piece.kind)),
                ],
              ),
              textDirection: direction,
              textScaler: scaler,
              // Signs of other fonts must not make single lines higher.
              strutStyle: StrutStyle.fromTextStyle(
                style,
                forceStrutHeight: true,
              ),
              selectionRegistrar: SelectionContainer.maybeOf(context),
              // The marks paint the selection.
              selectionColor: Colors.transparent,
            ),
          ),
        ),
      ),
    );
  }
}
