import 'dart:async';
import 'dart:ui' show SemanticsRole, clampDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_off_fade.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/delayed_share.dart';
import 'package:make_it_sound_natural/widgets/segment_row.dart';

/// One choice of an [AppSegmentedControl].
@immutable
class AppSegment<T> {
  /// Creates a choice.
  const AppSegment({required this.value, required this.label, this.key});

  /// What is reported when this one is chosen.
  final T value;

  /// The word on it.
  final String label;

  /// Key of the part that is clicked.
  final Key? key;
}

/// A row of choices, one of which is chosen. Its fill slides to another choice.
///
/// The colours come from the nearest [AppHueScope]. Tab reaches one of the
/// choices, the arrow keys go to another one and choose it.
class AppSegmentedControl<T> extends StatefulWidget {
  /// Creates a row of choices.
  const AppSegmentedControl({
    required this.segments,
    required this.selected,
    required this.onChanged,
    super.key,
    this.onChosenAgain,
    this.semanticLabel,
    this.isCompact = true,
    this.isExpanded = false,
    this.semanticHint,
  });

  /// The choices in the order in which they stand.
  final List<AppSegment<T>> segments;

  /// Value of the chosen one. Without a match nothing is chosen. The first
  /// value after null is there at once.
  final T? selected;

  /// Called with another choice. Null turns the control off.
  final ValueChanged<T>? onChanged;

  /// Called when the chosen one is clicked again.
  final VoidCallback? onChosenAgain;

  /// What is chosen here, for a screen reader.
  final String? semanticLabel;

  /// Whether it is as low as in the settings.
  final bool isCompact;

  /// Whether the choices share the whole width.
  final bool isExpanded;

  /// What a choice leads to, for a screen reader. It is said after the
  /// [semanticLabel].
  final String? semanticHint;

  @override
  State<AppSegmentedControl<T>> createState() => _AppSegmentedControlState<T>();
}

class _AppSegmentedControlState<T> extends State<AppSegmentedControl<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slide = AnimationController(
    vsync: this,
    value: 1,
  );
  late final Animation<double> _curvedSlide = _slide.drive(
    CurveTween(curve: AppMotion.curve),
  );
  late List<FocusNode> _focusNodes = _createFocusNodes();
  bool _hasFocus = false;

  List<FocusNode> _createFocusNodes() => [
    for (final segment in widget.segments)
      FocusNode(debugLabel: 'AppSegment ${segment.value}'),
  ];

  void _disposeFocusNodes() {
    for (final node in _focusNodes) {
      node.dispose();
    }
  }

  @override
  void didUpdateWidget(AppSegmentedControl<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.segments.length != oldWidget.segments.length) {
      _disposeFocusNodes();
      _focusNodes = _createFocusNodes();
    }
    // The first choice after none has nowhere to slide from.
    if (oldWidget.selected != null && widget.selected != oldWidget.selected) {
      _slide.duration = AppMotion.of(context, AppMotion.move);
      unawaited(_slide.forward(from: 0));
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    _disposeFocusNodes();
    super.dispose();
  }

  void _choose(int index) {
    final onChanged = widget.onChanged;
    if (onChanged == null) return;
    final value = widget.segments[index].value;
    if (value == widget.selected) {
      widget.onChosenAgain?.call();
    } else {
      onChanged(value);
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final forward = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    final step = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      LogicalKeyboardKey.arrowRight => forward,
      LogicalKeyboardKey.arrowLeft => -forward,
      _ => 0,
    };
    if (step == 0) return KeyEventResult.ignored;
    // While a choice is being saved, the focus stays with it.
    if (widget.onChanged == null) return KeyEventResult.handled;
    final from = _focusNodes.indexWhere((node) => node.hasFocus);
    final to = (from + step) % _focusNodes.length;
    _focusNodes[to].requestFocus();
    _choose(to);
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final look = _SegmentLook.of(context, isCompact: widget.isCompact);
    final isEnabled = widget.onChanged != null;
    final chosen = widget.segments.indexWhere(
      (segment) => segment.value == widget.selected,
    );
    return Semantics(
      role: SemanticsRole.radioGroup,
      container: true,
      explicitChildNodes: true,
      label: widget.semanticLabel,
      hint: widget.semanticHint,
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        includeSemantics: false,
        onFocusChange: (value) => setState(() => _hasFocus = value),
        onKeyEvent: _onKey,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: look.fill,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: SegmentRow(
              chosen: chosen < 0 ? null : chosen,
              slide: _curvedSlide,
              color: look.chosenFill,
              isExpanded: widget.isExpanded,
              children: [
                for (final (i, segment) in widget.segments.indexed)
                  Semantics(
                    inMutuallyExclusiveGroup: true,
                    checked: i == chosen,
                    enabled: isEnabled,
                    child: AppTap(
                      key: segment.key,
                      focusNode: _focusNodes[i],
                      radius: _corner,
                      isTraversable: i == (chosen < 0 ? 0 : chosen),
                      // Many settings turn their control off while they are
                      // being saved. It keeps the focus then, or the next key
                      // would reach nothing.
                      onTap: isEnabled || _hasFocus ? () => _choose(i) : null,
                      builder: (context, state) => _SegmentWord(
                        segment.label,
                        // A saved value that is read a little later just
                        // stands there. Only a change from one choice to
                        // another one moves.
                        key: ValueKey(widget.selected != null),
                        look: look,
                        isChosen: i == chosen,
                        isOff: !isEnabled,
                        isHovered: state.isHovered,
                        isPressed: state.isPressed,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Radius of one choice.
const double _corner = 22;

/// Colours and sizes for the place where the control stands.
@immutable
class _SegmentLook {
  const _SegmentLook({
    required this.fill,
    required this.words,
    required this.chosenFill,
    required this.chosenWords,
    required this.minHeight,
    required this.padding,
  });

  factory _SegmentLook.of(BuildContext context, {required bool isCompact}) {
    final styles = AppHueScope.buttonsOf(context);
    final hue = styles.hue;
    final isTint = styles.ground == AppGround.tint;
    final window = MediaQuery.sizeOf(context).width;
    // The words move closer together in a narrow window, so that the choices
    // stay in one row for longer.
    final side = isTint
        ? clampDouble(window * 0.014, 12, 20)
        : clampDouble(20 - (1060 - window) * 0.11, 11, 20);
    return _SegmentLook(
      fill: isTint ? hue.solid.withValues(alpha: 0.14) : hue.field,
      words: isTint ? hue.ink : styles.palette.ink,
      chosenFill: hue.solid,
      chosenWords: hue.onSolid,
      minHeight: isCompact ? 38 : 44,
      padding: EdgeInsets.symmetric(
        horizontal: side,
        vertical: isCompact ? 6 : 8,
      ),
    );
  }

  final Color fill;
  final Color words;
  final Color chosenFill;
  final Color chosenWords;
  final double minHeight;
  final EdgeInsets padding;
}

/// The word on a choice. It changes its colour when the fill passes below it.
class _SegmentWord extends StatelessWidget {
  const _SegmentWord(
    this.label, {
    required this.look,
    required this.isChosen,
    required this.isOff,
    required this.isHovered,
    required this.isPressed,
    super.key,
  });

  final String label;
  final _SegmentLook look;
  final bool isChosen;
  final bool isOff;
  final bool isHovered;
  final bool isPressed;

  static const Duration _change = Duration(milliseconds: 100);

  @override
  Widget build(BuildContext context) {
    // The fill leaves a word sooner than it reaches the next one.
    final wait = Duration(milliseconds: isChosen ? 70 : 50);
    final film = isChosen || isOff
        ? null
        : isPressed
        ? 0.16
        : isHovered
        ? 0.09
        : null;
    return AnimatedContainer(
      duration: AppMotion.of(context, AppMotion.fast),
      curve: Curves.ease,
      constraints: BoxConstraints(minHeight: look.minHeight),
      decoration: BoxDecoration(
        color: film == null ? null : look.chosenFill.withValues(alpha: film),
        borderRadius: BorderRadius.circular(_corner),
      ),
      child: Padding(
        padding: look.padding,
        child: Center(
          child: AppOffFade(
            isOff: isOff,
            opacity: 0.6,
            child: DelayedShare(
              isOn: isChosen,
              delay: AppMotion.of(context, wait),
              duration: AppMotion.of(context, _change),
              builder: (context, share, _) => Text(
                label,
                textAlign: TextAlign.center,
                style: AppTextStyles.strongOf(context).copyWith(
                  color: Color.lerp(look.words, look.chosenWords, share),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
