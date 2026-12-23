import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/theme/app_palette.dart';
import 'package:make_it_sound_natural/utils/line_geometry.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_tip.dart';
import 'package:make_it_sound_natural/widgets/appear.dart';
import 'package:make_it_sound_natural/widgets/correction_marks.dart';
import 'package:make_it_sound_natural/widgets/delayed_share.dart';
import 'package:make_it_sound_natural/widgets/pen_stroke.dart';

/// What the user does with a rewritten text.
class VariantCardFoot extends StatefulWidget {
  /// Creates the buttons of a card.
  const VariantCardFoot({
    required this.height,
    required this.isApplied,
    required this.isSelected,
    required this.hasMarks,
    required this.showsMarks,
    required this.onApply,
    required this.onCopy,
    required this.onFurther,
    super.key,
  });

  /// Height of the row with the buttons.
  final double height;

  /// Whether the text stands in the other app.
  final bool isApplied;

  /// Whether the keyboard acts on this card.
  final bool isSelected;

  /// Whether words are marked in the corrections of the text.
  final bool hasMarks;

  /// Whether these marks are on screen now, so that they need an explanation.
  final bool showsMarks;

  /// Puts the text into the other app. Null while the button has to wait.
  final VoidCallback? onApply;

  /// Copies the text. Null while the button has to wait.
  final VoidCallback? onCopy;

  /// Scrolls the text. Null when nothing more is below.
  final VoidCallback? onFurther;

  @override
  State<VariantCardFoot> createState() => _VariantCardFootState();
}

class _VariantCardFootState extends State<VariantCardFoot> {
  // The keyboard scrolls the text itself.
  final _further = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _further.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final styles = AppHueScope.buttonsOf(context);
    final isApplied = widget.isApplied;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
      child: SizedBox(
        height: widget.height,
        child: TooltipTheme(
          data: TooltipTheme.of(context).copyWith(preferBelow: false),
          child: CustomMultiChildLayout(
            delegate: _FootLayout(Directionality.of(context)),
            children: [
              LayoutId(
                id: _Part.apply,
                child: AppTip(
                  message: widget.isSelected && !isApplied ? '⌥↵' : null,
                  child: FilledButton(
                    onPressed: widget.onApply,
                    style: (isApplied ? styles.soft : styles.solid).copyWith(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(vertical: 7),
                      ),
                    ),
                    child: _Snug(child: _ApplyLabel(isApplied: isApplied)),
                  ),
                ),
              ),
              LayoutId(
                id: _Part.copy,
                child: IconButton(
                  onPressed: widget.onCopy,
                  style: styles.softRound,
                  tooltip: l10n.copy,
                  icon: AppIcon(AppIcons.copy, semanticLabel: l10n.copy),
                ),
              ),
              if (widget.hasMarks)
                LayoutId(
                  id: _Part.legend,
                  child: _WhereItFits(
                    child: _Legend(isShown: widget.showsMarks),
                  ),
                ),
              if (widget.onFurther != null)
                LayoutId(
                  id: _Part.further,
                  child: _WhereItFits(
                    child: Appear(
                      // Not before the text has its room.
                      delay: const Duration(milliseconds: 300),
                      duration: AppMotion.fade,
                      child: IconButton(
                        focusNode: _further,
                        onPressed: widget.onFurther,
                        style: styles.softRound,
                        tooltip: l10n.scrollFurther,
                        icon: AppIcon(
                          AppIcons.chevronDown,
                          semanticLabel: l10n.scrollFurther,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _Part { apply, copy, legend, further }

class _FootLayout extends MultiChildLayoutDelegate {
  _FootLayout(this.direction);

  static const double _gap = 8;

  final TextDirection direction;

  @override
  void performLayout(Size size) {
    final isLtr = direction == TextDirection.ltr;
    void place(_Part part, Size its, double start) => positionChild(
      part,
      Offset(
        isLtr ? start : size.width - start - its.width,
        (size.height - its.height) / 2,
      ),
    );
    Size layOut(_Part part, double room) => layoutChild(
      part,
      BoxConstraints(
        maxWidth: math.max(0, room),
        maxHeight: size.height,
      ),
    );

    // The narrow card of a small window with large letters leaves less room
    // than the label wants.
    final copy = layOut(_Part.copy, size.width);
    final apply = layOut(_Part.apply, size.width - copy.width - _gap);
    place(_Part.apply, apply, 0);
    place(_Part.copy, copy, apply.width + _gap);

    final start = apply.width + _gap + copy.width + _gap;
    var end = start;
    if (hasChild(_Part.legend)) {
      const space = 10.0;
      final legend = layOut(_Part.legend, size.width - start - space);
      place(_Part.legend, legend, start + space);
      end = legend.isEmpty ? size.width : start + space + legend.width;
    }
    if (hasChild(_Part.further)) {
      final further = layOut(_Part.further, size.width - end);
      place(_Part.further, further, size.width - further.width);
    }
  }

  @override
  bool shouldRelayout(_FootLayout oldDelegate) =>
      oldDelegate.direction != direction;
}

/// Says what the button does, or that it has been done. Both have the same
/// width, so that nothing moves in between.
class _ApplyLabel extends StatelessWidget {
  const _ApplyLabel({required this.isApplied});

  final bool isApplied;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Keeps the place of the label that is not there.
          ExcludeSemantics(
            child: Visibility.maintain(
              visible: false,
              child: isApplied
                  ? _words(context, l10n.apply)
                  : _withCheck(_words(context, l10n.applied)),
            ),
          ),
          AnimatedSwitcher(
            duration: AppMotion.of(context, AppMotion.fast),
            transitionBuilder: AppMotion.fadeOver,
            child: isApplied
                ? _withCheck(Text(l10n.applied, softWrap: false))
                : Text(l10n.apply, softWrap: false),
          ),
        ],
      ),
    );
  }

  /// As in AppButtonLabel: the icon has room of its own around it, the words
  /// have none.
  static Widget _withCheck(Widget words) => Padding(
    padding: const EdgeInsetsDirectional.only(end: 2),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [const AppIcon(AppIcons.check, stroke: 2.6), words],
    ),
  );

  /// Looks like a [Text], but nothing that searches for texts finds it.
  static Widget _words(BuildContext context, String text) => RichText(
    text: TextSpan(text: text, style: DefaultTextStyle.of(context).style),
    textScaler: MediaQuery.textScalerOf(context),
    softWrap: false,
  );
}

/// Explains the marks in the text above it.
class _Legend extends StatelessWidget {
  const _Legend({required this.isShown});

  final bool isShown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final palette = AppPalette.of(context);
    final hue = AppHueScope.of(context);
    final style = AppTextStyles.smallOf(context);
    final em = style.fontSize ?? 12;
    const come = Duration(milliseconds: 200);
    return ExcludeSemantics(
      excluding: !isShown,
      child: DelayedShare(
        isOn: isShown,
        delay: AppMotion.of(
          context,
          isShown ? AppMotion.waitForRoom : Duration.zero,
        ),
        duration: AppMotion.of(context, isShown ? come : AppMotion.fast),
        builder: (context, share, words) =>
            Opacity(opacity: share, child: words),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          // A space, less the edge that the field has beside its word.
          spacing: 0.145 * em,
          children: [
            CustomPaint(
              foregroundPainter: _StrikePainter(
                l10n.editsRemoved,
                fontSize: em,
                color: palette.ring.first,
              ),
              child: Text(
                l10n.editsRemoved,
                softWrap: false,
                style: style.copyWith(color: inkOfRemoved(palette)),
              ),
            ),
            Container(
              padding: EdgeInsets.symmetric(horizontal: 0.2 * em),
              decoration: BoxDecoration(
                color: hue.solid.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(0.35 * em),
              ),
              child: Text(
                l10n.editsAdded,
                softWrap: false,
                style: style.copyWith(
                  color: hue.ink,
                  fontWeight: FontWeight.w500,
                  height: 1.345,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Strikes out the removed word with the pen that is used in the text.
class _StrikePainter extends CustomPainter {
  const _StrikePainter(
    this.word, {
    required this.fontSize,
    required this.color,
  });

  final String word;
  final double fontSize;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect(:top, :bottom) = lettersOfLine(Offset.zero & size, fontSize);
    final letters = Rect.fromLTRB(-1.5, top, size.width + 1.5, bottom);
    canvas.drawPath(
      penStrike(letters, word, seed: 0),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_StrikePainter oldDelegate) =>
      oldDelegate.word != word ||
      oldDelegate.fontSize != fontSize ||
      oldDelegate.color != color;
}

/// Keeps the usual space of a button beside its label as long as there is room
/// for it. A label that is too long takes most of that space.
class _Snug extends SingleChildRenderObjectWidget {
  const _Snug({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderSnug();
}

class _RenderSnug extends RenderShiftedBox {
  _RenderSnug() : super(null);

  static const double _space = 18;

  /// The rounded ends of the button stay free.
  static const double _leastSpace = 8;

  static BoxConstraints _roomIn(BoxConstraints constraints) => BoxConstraints(
    maxWidth: math.max(0, constraints.maxWidth - 2 * _leastSpace),
    maxHeight: constraints.maxHeight,
  );

  @override
  void performLayout() {
    final label = child!..layout(_roomIn(constraints), parentUsesSize: true);
    size = constraints.constrain(
      Size(label.size.width + 2 * _space, label.size.height),
    );
    (label.parentData! as BoxParentData).offset =
        size.center(Offset.zero) - label.size.center(Offset.zero);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final label = child!.getDryLayout(_roomIn(constraints));
    return constraints.constrain(
      Size(label.width + 2 * _space, label.height),
    );
  }
}

/// Shows its child only when there is room for all of it.
class _WhereItFits extends SingleChildRenderObjectWidget {
  const _WhereItFits({required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWhereItFits();
}

class _RenderWhereItFits extends RenderProxyBox {
  bool _fits = true;

  @override
  void performLayout() {
    final child = this.child!
      ..layout(
        BoxConstraints(maxHeight: constraints.maxHeight),
        parentUsesSize: true,
      );
    _fits = child.size.width <= constraints.maxWidth;
    size = _fits ? child.size : Size.zero;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_fits) super.paint(context, offset);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _fits && super.hitTest(result, position: position);

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    if (_fits) super.visitChildrenForSemantics(visitor);
  }
}
