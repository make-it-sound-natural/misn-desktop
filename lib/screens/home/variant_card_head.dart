import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_mode.dart';
import 'package:make_it_sound_natural/theme/app_button_styles.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_icon.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_tap.dart';
import 'package:make_it_sound_natural/widgets/app_tip.dart';
import 'package:make_it_sound_natural/widgets/appear.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// The upper part of a card: the wave of the style, its name, and below it
/// what the style is like or, with a text, how much of it was corrected.
class VariantCardHead extends StatelessWidget {
  /// Creates the upper part of the card of [kind].
  const VariantCardHead({
    required this.kind,
    required this.layout,
    required this.waveHeight,
    required this.mode,
    required this.slimness,
    required this.corrections,
    required this.isApplied,
    required this.isBusy,
    required this.hasFlash,
    required this.editsFocus,
    required this.closeFocus,
    required this.onOpen,
    required this.onClose,
    super.key,
  });

  /// The style.
  final CorrectionVariantKind kind;

  /// The sizes of the page right now.
  final RewriteLayout layout;

  /// Height of the wave right now.
  final double waveHeight;

  /// What the card shows.
  final VariantCardMode mode;

  /// How far the card is on its way to its smallest width, from 0 to 1.
  final double slimness;

  /// The corrections of the text, null while there is none.
  final TextCorrections? corrections;

  /// Whether the text stands in the other app.
  final bool isApplied;

  /// Whether a new text is on its way.
  final bool isBusy;

  /// Whether the user has applied the text a moment ago.
  final bool hasFlash;

  /// Focus of the button that opens the corrections.
  final FocusNode editsFocus;

  /// Focus of the button that closes them.
  final FocusNode closeFocus;

  /// Opens the corrections.
  final VoidCallback onOpen;

  /// Goes back to all cards.
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hue = AppHueScope.of(context);
    final scale = AppTextStyles.scaleOf(context);
    final atStart = AlignmentDirectional.centerStart.resolve(
      Directionality.of(context),
    );
    final width = layout.textWidth;
    final corrections = this.corrections;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: waveHeight,
            child: OverflowBox(
              alignment: atStart,
              minWidth: width,
              maxWidth: width,
              child: ToneWave(
                tone: kind,
                color: hue.line,
                amplitude: hasFlash ? 1.35 : 1,
                isRunning: isBusy,
                room: mode == VariantCardMode.slim
                    ? layout.slimTextWidth
                    : null,
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 1.3 * layout.nameSize,
            child: OverflowBox(
              alignment: atStart,
              minWidth: 0,
              maxWidth: double.infinity,
              child: Transform.scale(
                scale: 1 - 0.26 * slimness,
                alignment: atStart,
                child: Semantics(
                  header: true,
                  child: Text(
                    l10n.correctionVariantLabel(kind),
                    softWrap: false,
                    style: AppTextStyles.groupTitleOf(context).copyWith(
                      fontSize: layout.nameSize,
                      height: 1.3,
                      color: hue.ink,
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            height: 10 + 16 * scale,
            child: corrections == null
                ? _Hint(kind: kind, layout: layout)
                : Appear(
                    child: _Note(
                      kind: kind,
                      corrections: corrections,
                      mode: mode,
                      room: width + slimness * (layout.slimTextWidth - width),
                      colors: _ChipColors.of(context, isOnDeepField: isApplied),
                      isBusy: isBusy,
                      editsFocus: editsFocus,
                      closeFocus: closeFocus,
                      onOpen: onOpen,
                      onClose: onClose,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// What the style is like, in one line.
class _Hint extends StatelessWidget {
  const _Hint({required this.kind, required this.layout});

  final CorrectionVariantKind kind;
  final RewriteLayout layout;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.smallOf(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        AppLocalizations.of(context)!.correctionVariantHint(kind),
        maxLines: 1,
        softWrap: false,
        style: style.copyWith(
          color: AppHueScope.of(context).ink,
          fontSize: layout.hintSize(style.fontSize!),
        ),
      ),
    );
  }
}

/// Colours of the small parts below the name.
class _ChipColors {
  const _ChipColors({
    required this.fill,
    required this.hover,
    required this.card,
  });

  factory _ChipColors.of(BuildContext context, {required bool isOnDeepField}) {
    final hue = AppHueScope.of(context);
    Color mix(double share) => Color.lerp(hue.field, hue.solid, share)!;
    return isOnDeepField
        ? _ChipColors(fill: hue.field, hover: mix(0.08), card: mix(0.15))
        : _ChipColors(fill: mix(0.14), hover: mix(0.26), card: hue.field);
  }

  final Color fill;
  final Color hover;

  /// The card itself. A key inside of a button lets it shine through.
  final Color card;
}

/// The key that chooses the style, the button with the number of corrections,
/// and, while they are open, the way back.
class _Note extends StatelessWidget {
  const _Note({
    required this.kind,
    required this.corrections,
    required this.mode,
    required this.room,
    required this.colors,
    required this.isBusy,
    required this.editsFocus,
    required this.closeFocus,
    required this.onOpen,
    required this.onClose,
  });

  final CorrectionVariantKind kind;
  final TextCorrections corrections;
  final VariantCardMode mode;

  /// Width that the key and the button may have. Long words get smaller.
  final double room;
  final _ChipColors colors;
  final bool isBusy;
  final FocusNode editsFocus;
  final FocusNode closeFocus;
  final VoidCallback onOpen;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final isOpen = mode == VariantCardMode.open;
    return CustomMultiChildLayout(
      delegate: _NoteLayout(Directionality.of(context), room: room),
      children: [
        LayoutId(
          id: _NotePart.edits,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: _NoteLayout.gap,
              children: [
                AppKeyCaps(
                  keys: ['⌥${kind.index + 1}'],
                  height: _chipHeight(context),
                  color: colors.fill,
                  ink: AppHueScope.of(context).ink,
                ),
                _EditsButton(
                  corrections: corrections,
                  mode: mode,
                  colors: colors,
                  focusNode: editsFocus,
                  onTap: isOpen ? onClose : onOpen,
                ),
              ],
            ),
          ),
        ),
        if (isOpen)
          LayoutId(
            id: _NotePart.close,
            child: Appear(
              delay: AppMotion.waitForRoom,
              duration: AppMotion.fade,
              child: _CloseButton(
                colors: colors,
                focusNode: closeFocus,
                isKeyOn: !isBusy,
                onTap: onClose,
              ),
            ),
          ),
      ],
    );
  }
}

enum _NotePart { edits, close }

/// A card may be too narrow for the row while it changes its width. The card
/// cuts off what does not fit.
class _NoteLayout extends MultiChildLayoutDelegate {
  _NoteLayout(this.direction, {required this.room});

  static const double gap = 6;

  final TextDirection direction;
  final double room;

  @override
  void performLayout(Size size) {
    final isLtr = direction == TextDirection.ltr;
    final edits = layoutChild(
      _NotePart.edits,
      BoxConstraints(maxWidth: room, maxHeight: size.height),
    );
    positionChild(
      _NotePart.edits,
      Offset(
        isLtr ? 0 : size.width - edits.width,
        (size.height - edits.height) / 2,
      ),
    );
    if (!hasChild(_NotePart.close)) return;
    final close = layoutChild(
      _NotePart.close,
      BoxConstraints(
        maxWidth: math.max(0, size.width - edits.width - gap),
        maxHeight: size.height,
      ),
    );
    positionChild(
      _NotePart.close,
      Offset(
        isLtr ? size.width - close.width : 0,
        (size.height - close.height) / 2,
      ),
    );
  }

  @override
  bool shouldRelayout(_NoteLayout oldDelegate) =>
      oldDelegate.direction != direction || oldDelegate.room != room;
}

/// Height of a small button on a card.
double _chipHeight(BuildContext context) =>
    8 + 14 * AppTextStyles.scaleOf(context);

/// The words of these buttons stand on one line with the key beside them.
TextStyle _chipStyle(BuildContext context) =>
    AppTextStyles.smallOf(context).copyWith(
      fontWeight: FontWeight.w500,
      height: 1.5,
      color: AppHueScope.of(context).ink,
    );

/// A small button on a card. Without [onTap] only its words are there.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.colors,
    required this.focusNode,
    required this.onTap,
    required this.padding,
    required this.child,
  });

  final _ChipColors colors;
  final FocusNode focusNode;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => AppTap(
    focusNode: focusNode,
    onTap: onTap,
    // The key and the name of the style are close.
    ringGap: 0,
    builder: (context, state) => AppPressScale(
      isPressed: state.isPressed,
      child: AnimatedContainer(
        duration: AppMotion.of(context, AppMotion.fast),
        height: _chipHeight(context),
        padding: padding,
        decoration: BoxDecoration(
          color: onTap == null
              ? colors.fill.withValues(alpha: 0)
              : state.isHovered
              ? colors.hover
              : colors.fill,
          borderRadius: BorderRadius.circular(99),
        ),
        child: child,
      ),
    ),
  );
}

/// How much was corrected. It opens the corrections and closes them again.
class _EditsButton extends StatelessWidget {
  const _EditsButton({
    required this.corrections,
    required this.mode,
    required this.colors,
    required this.focusNode,
    required this.onTap,
  });

  final TextCorrections corrections;
  final VariantCardMode mode;
  final _ChipColors colors;
  final FocusNode focusNode;
  final VoidCallback onTap;

  static const double _arrowSize = 14;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isSlim = mode == VariantCardMode.slim;
    final isOpen = mode == VariantCardMode.open;
    return AppTip(
      message: mode == VariantCardMode.four ? l10n.showEdits : null,
      childHeight: _chipHeight(context),
      child: MergeSemantics(
        child: Semantics(
          button: true,
          enabled: !isSlim,
          expanded: isOpen,
          child: _Chip(
            colors: colors,
            focusNode: focusNode,
            // The whole slim card is one button.
            onTap: isSlim ? null : onTap,
            // Without a fill the words themselves stand beside the key. They
            // have all the room in a slim card, so that they keep their size.
            padding: isSlim
                ? EdgeInsets.zero
                : const EdgeInsetsDirectional.only(start: 9, end: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: isSlim ? 0 : 3,
              children: [
                Text(
                  corrections.isNewText
                      ? l10n.editsNewText
                      : l10n.editsCount(corrections.count),
                  softWrap: false,
                  style: _chipStyle(context),
                ),
                SizedBox(
                  width: isSlim ? 0 : _arrowSize,
                  child: OverflowBox(
                    maxWidth: _arrowSize,
                    alignment: AlignmentDirectional.centerStart,
                    child: AnimatedOpacity(
                      opacity: isSlim ? 0 : 1,
                      duration: AppMotion.of(context, AppMotion.fast),
                      child: AnimatedRotation(
                        turns: isOpen ? 0.5 : 0,
                        duration: AppMotion.of(context, AppMotion.move),
                        curve: AppMotion.curve,
                        child: AppIcon(
                          AppIcons.chevronRight,
                          size: _arrowSize,
                          stroke: 2.6,
                          color: AppHueScope.of(context).ink,
                        ),
                      ),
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

/// Goes back to all four cards.
class _CloseButton extends StatelessWidget {
  const _CloseButton({
    required this.colors,
    required this.focusNode,
    required this.isKeyOn,
    required this.onTap,
  });

  final _ChipColors colors;
  final FocusNode focusNode;

  /// Whether Escape does the same. During a run it stops the run first.
  final bool isKeyOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      // As wide as one line, or as there is room.
      child: IntrinsicWidth(
        child: _Chip(
          colors: colors,
          focusNode: focusNode,
          onTap: onTap,
          padding: const EdgeInsetsDirectional.only(start: 10, end: 3),
          // Without room the key wraps into a second line, and that one is
          // cut off.
          child: Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            clipBehavior: Clip.hardEdge,
            children: [
              SizedBox(height: _chipHeight(context)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  AppLocalizations.of(context)!.allStyles,
                  softWrap: false,
                  style: _chipStyle(context),
                ),
              ),
              // With the padding as much room as at the start.
              const SizedBox(width: 7),
              ExcludeSemantics(
                child: AnimatedOpacity(
                  // As pale as a button that is off.
                  opacity: isKeyOn ? 1 : 0.45,
                  duration: AppMotion.of(context, AppMotion.fast),
                  child: Container(
                    constraints: BoxConstraints(
                      minWidth: 20 * AppTextStyles.scaleOf(context),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      color: colors.card,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      'Esc',
                      textAlign: TextAlign.center,
                      style: _chipStyle(context),
                    ),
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
