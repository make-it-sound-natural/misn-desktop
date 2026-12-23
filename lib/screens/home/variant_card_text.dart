import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_mode.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/utils/reading_direction.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_edges.dart';
import 'package:make_it_sound_natural/widgets/appear.dart';
import 'package:make_it_sound_natural/widgets/corrected_text.dart';
import 'package:make_it_sound_natural/widgets/delayed_share.dart';

/// The text of a card, or its corrections while the card is open.
///
/// Both are laid out for their final widths, so that no line breaks anew while
/// the card gets wider or narrower.
class VariantCardText extends StatelessWidget {
  /// Creates the text of a card.
  const VariantCardText({
    required this.text,
    required this.corrections,
    required this.mode,
    required this.layout,
    required this.scroll,
    required this.correctionsScroll,
    required this.onSelected,
    required this.onMoreBelow,
    required this.onMoreCorrectionsBelow,
    required this.onTapBeside,
    super.key,
  });

  /// The rewritten text.
  final String text;

  /// What was corrected in it.
  final TextCorrections corrections;

  /// What the card shows.
  final VariantCardMode mode;

  /// The sizes of the page right now.
  final RewriteLayout layout;

  /// Scrolls the text.
  final ScrollController scroll;

  /// Scrolls the corrections.
  final ScrollController correctionsScroll;

  /// Hears whether a part of the text is selected.
  final ValueChanged<bool> onSelected;

  /// Hears whether the text goes on below its lower edge.
  final ValueChanged<bool> onMoreBelow;

  /// Hears whether the corrections go on below their lower edge.
  final ValueChanged<bool> onMoreCorrectionsBelow;

  /// Hears clicks beside the text.
  final VoidCallback onTapBeside;

  static const EdgeInsets _padding = EdgeInsets.fromLTRB(
    RewriteLayout.cardPadding,
    6,
    RewriteLayout.cardPadding,
    0,
  );

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.bodyOf(context);
    return Stack(
      children: [
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: layout.cardWidth,
          child: _Layer(
            isShown: mode == VariantCardMode.four,
            // It keeps its place in the text.
            staysAlive: true,
            child: _PlainText(
              text: text,
              result: corrections,
              style: style.copyWith(
                fontSize: layout.editorFontSize,
                height: RewriteLayout.textLineHeight,
              ),
              padding: _padding,
              scroll: scroll,
              onSelected: onSelected,
              onMoreBelow: onMoreBelow,
              onTapBeside: onTapBeside,
            ),
          ),
        ),
        PositionedDirectional(
          start: 0,
          top: 0,
          bottom: 0,
          width: layout.wideWidth,
          child: _Layer(
            isShown: mode == VariantCardMode.open,
            child: AppScrollEdges(
              onMoreBelow: onMoreCorrectionsBelow,
              child: CorrectedText(
                key: ObjectKey(corrections),
                corrections: corrections,
                hue: AppHueScope.of(context),
                style: style.copyWith(
                  fontSize: layout.editorFontSize + 2,
                  height: 1.75,
                ),
                controller: correctionsScroll,
                padding: _padding,
                note: _noteOf(context),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Why no word is marked.
  String? _noteOf(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    if (corrections.isNewText) return l10n.editsWholeNote;
    return corrections.count == 0 ? l10n.editsNoneNote : null;
  }
}

/// One of the two texts. They never lie on each other: one goes before the
/// other comes.
class _Layer extends StatelessWidget {
  const _Layer({
    required this.isShown,
    required this.child,
    this.staysAlive = false,
  });

  final bool isShown;

  /// Whether the child is kept while nobody sees it.
  final bool staysAlive;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const wait = Duration(milliseconds: 100);
    const come = Duration(milliseconds: 200);
    return DelayedShare(
      isOn: isShown,
      delay: AppMotion.of(context, isShown ? wait : Duration.zero),
      duration: AppMotion.of(context, isShown ? come : AppMotion.fast),
      builder: (context, opacity, child) =>
          opacity == 0 && !isShown && !staysAlive
          ? const SizedBox.shrink()
          : IgnorePointer(
              ignoring: !isShown,
              child: ExcludeSemantics(
                excluding: !isShown,
                child: ExcludeFocus(
                  excluding: !isShown,
                  child: Opacity(opacity: opacity, child: child),
                ),
              ),
            ),
      child: child,
    );
  }
}

/// The rewritten text. A part of it can be selected, and a click beside it
/// counts as a click on the card.
class _PlainText extends StatefulWidget {
  const _PlainText({
    required this.text,
    required this.result,
    required this.style,
    required this.padding,
    required this.scroll,
    required this.onSelected,
    required this.onMoreBelow,
    required this.onTapBeside,
  });

  final String text;

  /// Another one for every result: a new text slides in from its beginning,
  /// even when it is the same as the last one.
  final Object result;
  final TextStyle style;
  final EdgeInsets padding;
  final ScrollController scroll;
  final ValueChanged<bool> onSelected;
  final ValueChanged<bool> onMoreBelow;
  final VoidCallback onTapBeside;

  @override
  State<_PlainText> createState() => _PlainTextState();
}

class _PlainTextState extends State<_PlainText> {
  // There is nothing to do here with the keyboard, so Tab goes on.
  final _focus = FocusNode(skipTraversal: true);
  final GlobalKey _text = GlobalKey();

  /// Where a click beside the text has begun.
  Offset? _pressed;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  bool _isBesideText(Offset position) {
    final text = _text.currentContext?.findRenderObject();
    return text is RenderBox &&
        !(Offset.zero & text.size).contains(text.globalToLocal(position));
  }

  void _onPointerDown(PointerDownEvent event) {
    final isBeside =
        event.buttons == kPrimaryButton && _isBesideText(event.position);
    _pressed = isBeside ? event.position : null;
  }

  void _onPointerUp(PointerUpEvent event) {
    final pressed = _pressed;
    _pressed = null;
    if (pressed == null || !_isBesideText(event.position)) return;
    if ((event.position - pressed).distance <= kTouchSlop) widget.onTapBeside();
  }

  @override
  Widget build(BuildContext context) {
    // The selection goes when the user clicks somewhere else, but not when
    // they click on "Copy" in its menu, which belongs to the same region.
    return TextFieldTapRegion(
      onTapOutside: (_) => _focus.unfocus(),
      child: Listener(
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerUp,
        child: SelectionArea(
          // What was selected in the last text means nothing in this one.
          key: ObjectKey(widget.result),
          focusNode: _focus,
          onSelectionChanged: (selected) =>
              widget.onSelected(selected?.plainText.isNotEmpty ?? false),
          child: AppScrollEdges(
            onMoreBelow: widget.onMoreBelow,
            child: SingleChildScrollView(
              controller: widget.scroll,
              padding: widget.padding,
              child: Appear(
                duration: AppMotion.move,
                curve: AppMotion.curve,
                rise: 10,
                child: SizedBox(
                  key: _text,
                  width: double.infinity,
                  child: Text(
                    widget.text,
                    style: widget.style,
                    textDirection: readingDirectionOf(widget.text),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
