import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_foot.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_head.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_mode.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_text.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/appear.dart';
import 'package:make_it_sound_natural/widgets/sliding_value.dart';

/// One style on the main screen: its wave, its name, and the text that the
/// model has written in it.
class VariantCard extends StatefulWidget {
  /// Creates the card of [kind].
  const VariantCard({
    required this.kind,
    required this.layout,
    required this.scroll,
    required this.hasSelection,
    required this.onSelected,
    required this.onApply,
    required this.onCopy,
    required this.onOpen,
    required this.onClose,
    super.key,
    this.mode = VariantCardMode.four,
    this.slimness = 0,
    this.text,
    this.corrections,
    this.isWaiting = false,
    this.isMissing = false,
    this.isBusy = false,
    this.isSelected = false,
    this.isApplied = false,
    this.isDefault = false,
    this.hasFlash = false,
  }) : assert(
         (text == null) == (corrections == null),
         'A text comes with its corrections',
       ),
       assert(
         !isMissing || (text == null && !isWaiting),
         'A missing text is not there and not on its way',
       );

  /// The style.
  final CorrectionVariantKind kind;

  /// The sizes of the page right now.
  final RewriteLayout layout;

  /// What the card shows.
  final VariantCardMode mode;

  /// How far the card is on its way to its smallest width, from 0 to 1.
  final double slimness;

  /// The text in this style, null while there is none.
  final String? text;

  /// What was corrected in [text].
  final TextCorrections? corrections;

  /// Whether the card is high and has no text yet.
  final bool isWaiting;

  /// Whether the run has ended without a text in this style.
  final bool isMissing;

  /// Whether a rewrite goes on. The last text stays, but it only waits.
  final bool isBusy;

  /// Whether the keyboard acts on this card.
  final bool isSelected;

  /// Whether [text] stands in the other app.
  final bool isApplied;

  /// Whether the shortcut pastes this style.
  final bool isDefault;

  /// Whether the user has applied the text a moment ago.
  final bool hasFlash;

  /// Scrolls [text].
  final AppScrollController scroll;

  /// Tells whether text is selected in one of the cards.
  final ValueGetter<bool> hasSelection;

  /// Hears whether text is selected in this card.
  final ValueChanged<bool> onSelected;

  /// Puts [text] into the other app.
  final VoidCallback onApply;

  /// Copies [text].
  final VoidCallback onCopy;

  /// Opens the corrections of [text].
  final VoidCallback onOpen;

  /// Goes back to all cards.
  final VoidCallback onClose;

  @override
  State<VariantCard> createState() => _VariantCardState();
}

class _VariantCardState extends State<VariantCard>
    with TickerProviderStateMixin {
  late final _rise = SlidingValue(widget.isWaiting ? 1 : 0, vsync: this);
  late final _read = SlidingValue(_isDone ? 1 : 0, vsync: this);
  late final _slides = Listenable.merge([_rise, _read]);
  final _correctionsScroll = AppScrollController();
  final _editsFocus = FocusNode();
  final _closeFocus = FocusNode();
  final _slimFocus = FocusNode();

  bool _isHovered = false;
  bool _hasMoreBelow = false;
  bool _hasMoreCorrectionsBelow = false;

  /// Whether the click that goes on only takes a selection away.
  bool _clearsSelection = false;

  bool get _isOpen => widget.mode == VariantCardMode.open;
  bool get _isSlim => widget.mode == VariantCardMode.slim;

  /// Whether the run has ended for this card, with a text or without one.
  bool get _isDone => widget.text != null || widget.isMissing;

  /// Whether a click beside the text applies it.
  bool get _canApply =>
      widget.text != null &&
      !widget.isBusy &&
      widget.mode == VariantCardMode.four;

  @override
  void didUpdateWidget(VariantCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final isInstant = AppMotion.isReduced(context);
    _rise.slideTo(widget.isWaiting ? 1 : 0, isInstant: isInstant);
    _read.slideTo(_isDone ? 1 : 0, isInstant: isInstant);
    // The button that scrolls stays until the opened text has told more.
    if (!_isOpen) _hasMoreCorrectionsBelow = _hasMoreBelow;
    _keepFocus(oldWidget.mode);
  }

  /// Two buttons are gone after they have been pressed. Somebody who works
  /// with the keyboard goes on from the button that opens the corrections.
  void _keepFocus(VariantCardMode oldMode) {
    final pressed = switch (oldMode) {
      VariantCardMode.four => null,
      VariantCardMode.open => _closeFocus,
      VariantCardMode.slim => _slimFocus,
    };
    if (widget.mode == oldMode || !(pressed?.hasFocus ?? false)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editsFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    _rise.dispose();
    _read.dispose();
    _correctionsScroll.dispose();
    _editsFocus.dispose();
    _closeFocus.dispose();
    _slimFocus.dispose();
    super.dispose();
  }

  void _onTapBeside() {
    if (_canApply && !_clearsSelection && !widget.hasSelection()) {
      widget.onApply();
    }
  }

  void _scrollFurther() {
    final position = (_isOpen ? _correctionsScroll : widget.scroll).position;
    final target = math.min(
      position.pixels + 0.8 * position.viewportDimension,
      position.maxScrollExtent,
    );
    if (AppMotion.isReduced(context)) {
      position.jumpTo(target);
    } else {
      unawaited(
        position.animateTo(
          target,
          duration: const Duration(milliseconds: 320),
          curve: AppMotion.curve,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hue = AppPalette.of(context).ofTone(widget.kind);
    final hasText = widget.text != null;
    return AppHueScope(
      hue: hue,
      ground: widget.isApplied ? AppGround.deep : AppGround.tint,
      disabledOpacity: 1,
      // Tab and screen readers go through one card after the other.
      child: Semantics(
        container: true,
        explicitChildNodes: true,
        child: AppFocusGroup(
          child: MouseRegion(
            onEnter: (_) => setState(() => _isHovered = true),
            onExit: (_) => setState(() => _isHovered = false),
            child: Stack(
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                _Field(
                  hue: hue,
                  isDeep: widget.isApplied,
                  isSelected: widget.isSelected,
                  hover: !_isHovered || !hasText
                      ? null
                      : _isSlim
                      ? _Hover.opens
                      : _canApply
                      ? _Hover.applies
                      : null,
                  child: Listener(
                    onPointerDown: (_) =>
                        _clearsSelection = widget.hasSelection(),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      // Screen readers find the button.
                      excludeFromSemantics: true,
                      onTap: _canApply ? _onTapBeside : null,
                      child: ExcludeSemantics(
                        excluding: _isSlim && hasText,
                        child: ListenableBuilder(
                          listenable: _slides,
                          builder: (context, _) => _buildContent(),
                        ),
                      ),
                    ),
                  ),
                ),
                if (_isSlim && hasText)
                  MergeSemantics(
                    child: Semantics(
                      button: true,
                      label: l10n.showEditsOf(
                        l10n.correctionVariantLabel(widget.kind),
                      ),
                      child: AppTap(
                        radius: _Field.radius,
                        focusNode: _slimFocus,
                        onTap: widget.onOpen,
                        builder: (context, _) => const SizedBox.expand(),
                      ),
                    ),
                  ),
                if (widget.isDefault && hasText)
                  PositionedDirectional(
                    start: 0,
                    top: 0,
                    width: widget.layout.cardWidth,
                    child: _DefaultTag(
                      isShown: widget.mode == VariantCardMode.four,
                      isOnSelected: widget.isSelected,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent() {
    final layout = widget.layout;
    final text = widget.text;
    final corrections = widget.corrections;
    final canPress = !widget.isBusy && !_isSlim;
    final hasMoreBelow = _isOpen ? _hasMoreCorrectionsBelow : _hasMoreBelow;
    return CustomMultiChildLayout(
      delegate: _CardLayout(push: layout.pushHeight(_rise.value)),
      children: [
        LayoutId(
          id: _Part.head,
          child: VariantCardHead(
            kind: widget.kind,
            layout: layout,
            waveHeight: layout.waveHeight(
              rise: _rise.value,
              read: _read.value,
            ),
            mode: widget.mode,
            slimness: widget.slimness,
            corrections: corrections,
            isMissing: widget.isMissing,
            isApplied: widget.isApplied,
            isBusy: widget.isBusy,
            hasFlash: widget.hasFlash,
            editsFocus: _editsFocus,
            closeFocus: _closeFocus,
            onOpen: widget.onOpen,
            onClose: widget.onClose,
          ),
        ),
        if (text != null && corrections != null) ...[
          LayoutId(
            id: _Part.text,
            child: AnimatedOpacity(
              opacity: widget.isBusy ? 0.68 : 1,
              duration: AppMotion.of(context, AppMotion.move),
              child: VariantCardText(
                text: text,
                corrections: corrections,
                mode: widget.mode,
                layout: layout,
                scroll: widget.scroll,
                correctionsScroll: _correctionsScroll,
                onSelected: widget.onSelected,
                onMoreBelow: (value) => setState(() {
                  _hasMoreBelow = value;
                  if (!_isOpen) _hasMoreCorrectionsBelow = value;
                }),
                onMoreCorrectionsBelow: (value) =>
                    setState(() => _hasMoreCorrectionsBelow = value),
                onTapBeside: _onTapBeside,
              ),
            ),
          ),
          LayoutId(
            id: _Part.foot,
            child: Appear(
              child: AnimatedOpacity(
                opacity: _isSlim
                    ? 0
                    : widget.isBusy
                    ? 0.68
                    : 1,
                duration: AppMotion.of(context, AppMotion.fast),
                child: VariantCardFoot(
                  height: layout.buttonHeight,
                  isApplied: widget.isApplied,
                  isSelected: widget.isSelected,
                  hasMarks: corrections.count > 0 && !corrections.isNewText,
                  showsMarks: _isOpen,
                  onApply: canPress ? widget.onApply : null,
                  onCopy: canPress ? widget.onCopy : null,
                  onFurther: hasMoreBelow && !_isSlim ? _scrollFurther : null,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

enum _Part { head, text, foot }

/// The text takes the height that the head and the buttons leave. While the
/// card grows that may be less than nothing, and the card cuts off the rest.
class _CardLayout extends MultiChildLayoutDelegate {
  _CardLayout({required this.push});

  /// Space above the head.
  final double push;

  @override
  void performLayout(Size size) {
    final full = BoxConstraints.tightFor(width: size.width);
    final head = layoutChild(_Part.head, full);
    positionChild(_Part.head, Offset(0, push));
    if (!hasChild(_Part.text)) return;
    final top = push + head.height;
    final foot = layoutChild(_Part.foot, full);
    final height = math.max<double>(0, size.height - top - foot.height);
    layoutChild(
      _Part.text,
      BoxConstraints.tightFor(width: size.width, height: height),
    );
    positionChild(_Part.text, Offset(0, top));
    positionChild(_Part.foot, Offset(0, top + height));
  }

  @override
  bool shouldRelayout(_CardLayout oldDelegate) => oldDelegate.push != push;
}

/// What a click does, for the card that lies under the pointer.
enum _Hover { applies, opens }

/// The coloured field of a card, and the frame around it.
class _Field extends StatelessWidget {
  const _Field({
    required this.hue,
    required this.isDeep,
    required this.isSelected,
    required this.hover,
    required this.child,
  });

  static const double radius = 26;

  final AppHue hue;
  final bool isDeep;
  final bool isSelected;
  final _Hover? hover;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    Color mix(double share) => Color.lerp(hue.field, hue.solid, share)!;
    final corners = BorderRadius.circular(radius);
    final frame = isSelected
        ? BorderSide(color: hue.solid, width: 3)
        : hover == _Hover.applies
        ? BorderSide(color: mix(0.45), width: 2)
        : BorderSide.none;
    return TweenAnimationBuilder<Decoration>(
      tween: DecorationTween(
        end: BoxDecoration(
          color: hover == _Hover.opens
              ? mix(0.22)
              : isDeep
              ? mix(0.15)
              : hue.field,
          border: Border.fromBorderSide(frame),
          borderRadius: corners,
        ),
      ),
      duration: AppMotion.of(context, AppMotion.fast),
      builder: (context, decoration, child) =>
          DecoratedBox(decoration: decoration, child: child),
      child: ClipRRect(borderRadius: corners, child: child),
    );
  }
}

/// Marks the style that the shortcut pastes. It sits on the edge of the card.
class _DefaultTag extends StatelessWidget {
  const _DefaultTag({required this.isShown, required this.isOnSelected});

  final bool isShown;
  final bool isOnSelected;

  @override
  Widget build(BuildContext context) {
    final hue = AppHueScope.of(context);
    return IgnorePointer(
      child: AnimatedOpacity(
        opacity: isShown ? 1 : 0,
        duration: AppMotion.of(context, AppMotion.fast),
        child: Appear(
          child: Center(
            heightFactor: 1,
            child: FractionalTranslation(
              translation: const Offset(0, -0.5),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: isOnSelected ? hue.solid : AppPalette.of(context).page,
                  borderRadius: BorderRadius.circular(99),
                  boxShadow: [
                    if (!isOnSelected)
                      BoxShadow(color: hue.field, spreadRadius: 2),
                  ],
                ),
                child: Text(
                  AppLocalizations.of(context)!.variantDefaultTag,
                  softWrap: false,
                  style: AppTextStyles.smallOf(context).copyWith(
                    fontWeight: FontWeight.w500,
                    color: isOnSelected ? hue.onSolid : hue.ink,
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
