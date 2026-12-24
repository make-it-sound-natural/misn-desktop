import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/l10n/correction_variant_localizations.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_mode.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_note.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/app_hue_scope.dart';
import 'package:make_it_sound_natural/widgets/app_live_region.dart';
import 'package:make_it_sound_natural/widgets/appear.dart';
import 'package:make_it_sound_natural/widgets/tone_wave.dart';

/// The upper part of a card: the wave of the style, its name, and below it
/// what the style is like or, after a run, how much of its text was corrected.
class VariantCardHead extends StatelessWidget {
  /// Creates the upper part of the card of [kind].
  const VariantCardHead({
    required this.kind,
    required this.layout,
    required this.waveHeight,
    required this.mode,
    required this.slimness,
    required this.corrections,
    required this.isMissing,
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

  /// Whether the run has ended without a text in this style.
  final bool isMissing;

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
    final room = width + slimness * (layout.slimTextWidth - width);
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
            child: AppLiveRegion.status(
              message: isMissing
                  ? l10n.noTextInStyleOf(l10n.correctionVariantLabel(kind))
                  : null,
              child: isMissing
                  ? Appear(
                      child: _Line(
                        l10n.noTextInStyle,
                        layout: layout,
                        room: room,
                      ),
                    )
                  : corrections == null
                  ? _Line(
                      l10n.correctionVariantHint(kind),
                      layout: layout,
                      room: room,
                    )
                  : Appear(
                      child: VariantCardNote(
                        kind: kind,
                        corrections: corrections,
                        mode: mode,
                        room: room,
                        isApplied: isApplied,
                        isBusy: isBusy,
                        editsFocus: editsFocus,
                        closeFocus: closeFocus,
                        onOpen: onOpen,
                        onClose: onClose,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One line that says what the style is like, or that there is no text.
class _Line extends StatelessWidget {
  const _Line(this.words, {required this.layout, required this.room});

  final String words;
  final RewriteLayout layout;

  /// Width that the words may have. In a slim card they get smaller.
  final double room;

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.smallOf(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: room),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            words,
            softWrap: false,
            style: style.copyWith(
              color: AppHueScope.of(context).ink,
              fontSize: layout.hintSize(style.fontSize!),
            ),
          ),
        ),
      ),
    );
  }
}
