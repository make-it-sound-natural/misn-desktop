import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/auth_failure_panel.dart';
import 'package:make_it_sound_natural/screens/home/home_settings.dart';
import 'package:make_it_sound_natural/screens/home/results_row.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_controller.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/run_button.dart';
import 'package:make_it_sound_natural/screens/home/source_fields.dart';
import 'package:make_it_sound_natural/screens/home_flow_state.dart';
import 'package:make_it_sound_natural/services/appearance_controller.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/theme/app_design_tokens.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/utils/shortcut_formatter.dart';
import 'package:make_it_sound_natural/widgets/app_focus_group.dart';
import 'package:make_it_sound_natural/widgets/app_key_caps.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';
import 'package:make_it_sound_natural/widgets/passing_part.dart';
import 'package:make_it_sound_natural/widgets/sliding_value.dart';

/// The main screen below its header: the two fields, the ring button, and the
/// four styles, which grow when there is something to read in them.
class RewriteWorkspace extends StatefulWidget {
  /// Creates the workspace.
  const RewriteWorkspace({
    required this.rewrite,
    required this.settings,
    required this.source,
    required this.contextText,
    required this.onContextChanged,
    required this.onClearContext,
    required this.onCheckKey,
    super.key,
  });

  /// The run that goes on and its results.
  final RewriteController rewrite;

  /// The default style and the shortcuts.
  final HomeSettings settings;

  /// The text to rewrite.
  final TextEditingController source;

  /// What the model should know about it.
  final TextEditingController contextText;

  /// Saves the context.
  final VoidCallback onContextChanged;

  /// Empties the context.
  final VoidCallback onClearContext;

  /// Opens the settings of the provider.
  final VoidCallback onCheckKey;

  @override
  State<RewriteWorkspace> createState() => _RewriteWorkspaceState();
}

class _RewriteWorkspaceState extends State<RewriteWorkspace>
    with TickerProviderStateMixin {
  late final _unfold = SlidingValue(0, vsync: this);
  late final _share = SlidingValue(RewriteLayout.minShare, vsync: this);
  late final _hint = SlidingValue(1, vsync: this);
  late final _low = SlidingValue(
    RewriteLayout.lowFor(AppTextStyles.scaleOf(context)),
    vsync: this,
  );
  late final _lift = SlidingValue(0, vsync: this, duration: AppMotion.open);
  late final Listenable _slides = Listenable.merge([
    _unfold,
    _share,
    _hint,
    _low,
    _lift,
  ]);

  final _steadyShare = SteadyShare();
  final _heights = _TextHeights();
  double? _failureHeight;

  @override
  void dispose() {
    _unfold.dispose();
    _share.dispose();
    _hint.dispose();
    _low.dispose();
    _lift.dispose();
    super.dispose();
  }

  void _onFailureHeight(double height) {
    if (mounted) setState(() => _failureHeight = height);
  }

  /// Sends all sizes to where they belong now, and gives the page as it is
  /// when they are there.
  RewriteLayout _aim(BuildContext context, Size size, HomeFlowState flow) {
    final scale = AppTextStyles.scaleOf(context);
    final editorFontSize = AppearanceScope.maybePreferencesOf(
      context,
    ).editorFontSize;
    final isFailed = flow.phase == HomeFlowPhase.error;
    final isOpen = flow.isProcessing || flow.hasVariants;
    final isInstant = AppMotion.isReduced(context);
    void slide(SlidingValue value, double target) =>
        value.slideTo(target, isInstant: isInstant);

    slide(_unfold, isOpen ? 1 : 0);
    slide(_lift, isFailed || flow.openedIndex != null ? 1 : 0);
    slide(_hint, isOpen || isFailed ? 0 : 1);
    slide(
      _low,
      isFailed ? _failureHeight ?? _low.target : RewriteLayout.lowFor(scale),
    );
    final aimed = RewriteLayout(
      size: size,
      scale: scale,
      editorFontSize: editorFontSize,
      lift: _lift.target,
    );
    final textHeight = _heights.longestOf(context, flow, aimed);
    if (textHeight != null) {
      final share = _steadyShare.update(
        aimed.shareFor(textHeight),
        basis: (size, scale, editorFontSize),
      );
      slide(_share, share);
    }
    return RewriteLayout(
      size: size,
      scale: scale,
      editorFontSize: editorFontSize,
      unfold: _unfold.target,
      lift: _lift.target,
      share: _share.target,
      low: _low.target,
    );
  }

  RewriteLayout _layoutNow(RewriteLayout aimed) => RewriteLayout(
    size: aimed.size,
    scale: aimed.scale,
    editorFontSize: aimed.editorFontSize,
    unfold: _unfold.value,
    lift: _lift.value,
    share: _share.value,
    low: _low.value,
  );

  static Widget _place(_Part part, Widget child) => LayoutId(
    id: part,
    child: Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: OrdinalSortKey(part.index.toDouble()),
      child: FocusTraversalOrder(
        order: NumericFocusOrder(part.index.toDouble()),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final account = ShortcutService().account;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.rewrite, widget.settings, account]),
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final flow = widget.rewrite.state;
          final aimed = _aim(context, constraints.biggest, flow);
          final fields = SourceFields(
            source: widget.source,
            contextText: widget.contextText,
            isReading: flow.isProcessing,
            replaceShortcut: widget.settings.replaceShortcut,
            appendShortcut: widget.settings.appendShortcut,
            onSourceChanged: widget.rewrite.noteTyping,
            onContextChanged: () {
              widget.rewrite.noteTyping();
              widget.onContextChanged();
            },
            onClearContext: widget.onClearContext,
            onRestoreDraft: widget.rewrite.hasDraft
                ? widget.rewrite.restoreDraft
                : null,
            heightAtRest: aimed.bandHeight(),
          );
          final hint = _EmptyHint(
            shortcut: widget.settings.shortcut,
            isHosted: account?.hosted ?? false,
          );
          final run = AppToastTarget(
            placement: AppToastPlacement.beside,
            room: aimed.messageRoom,
            child: Center(
              child: ListenableBuilder(
                listenable: widget.source,
                builder: (context, _) {
                  final canRun =
                      flow.isProcessing ||
                      ((account?.ready ?? true) &&
                          widget.source.text.trim().isNotEmpty);
                  return RunButton(
                    isRunning: flow.isProcessing,
                    onPressed: canRun ? widget.rewrite.toggle : null,
                  );
                },
              ),
            ),
          );
          return AnimatedBuilder(
            animation: _slides,
            builder: (context, _) {
              final layout = _layoutNow(aimed);
              return AppFocusGroup(
                child: CustomMultiChildLayout(
                  delegate: _WorkspaceDelegate(layout, hint: _hint.value),
                  children: [
                    _place(_Part.fields, fields),
                    if (_hint.value > 0 && layout.hasRoomForHint)
                      _place(
                        _Part.hint,
                        Opacity(
                          // Gone before the cards slide over it.
                          opacity: math.max(0, 2 * _hint.value - 1),
                          child: hint,
                        ),
                      ),
                    _place(
                      _Part.results,
                      _Results(
                        rewrite: widget.rewrite,
                        defaultVariant: widget.settings.defaultVariant,
                        layout: layout,
                        onCheckKey: widget.onCheckKey,
                        onFailureHeight: _onFailureHeight,
                      ),
                    ),
                    // The ring lies on the edges of its neighbours.
                    _place(_Part.run, run),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}

/// The parts of the page, in the order in which Tab and screen readers go
/// through them. The ring reaches into its neighbours, so their places do not
/// tell it.
enum _Part { fields, run, hint, results }

class _WorkspaceDelegate extends MultiChildLayoutDelegate {
  _WorkspaceDelegate(this.layout, {required this.hint});

  final RewriteLayout layout;

  /// Share of its height that the hint takes.
  final double hint;

  @override
  void performLayout(Size size) {
    var hintHeight = 0.0;
    if (hasChild(_Part.hint)) {
      final natural = layoutChild(
        _Part.hint,
        BoxConstraints.tightFor(width: size.width),
      );
      hintHeight = natural.height * hint;
    }
    final fields = layoutChild(
      _Part.fields,
      BoxConstraints.tight(
        Size(size.width, layout.bandHeight(hintHeight: hintHeight)),
      ),
    );
    final results = layoutChild(
      _Part.results,
      BoxConstraints.tight(
        Size(size.width, layout.floorHeight(hintHeight: hintHeight)),
      ),
    );
    final run = layoutChild(
      _Part.run,
      BoxConstraints.tight(Size(size.width, RunButton.ringSize)),
    );
    positionChild(_Part.fields, Offset.zero);
    positionChild(
      _Part.run,
      Offset(0, fields.height + layout.buttonCentre - run.height / 2),
    );
    if (hasChild(_Part.hint)) {
      positionChild(
        _Part.hint,
        Offset(0, fields.height + layout.middleHeight),
      );
    }
    positionChild(_Part.results, Offset(0, size.height - results.height));
  }

  @override
  bool shouldRelayout(_WorkspaceDelegate oldDelegate) => true;
}

/// The cards, or the message that the provider has rejected the key.
class _Results extends StatelessWidget {
  const _Results({
    required this.rewrite,
    required this.defaultVariant,
    required this.layout,
    required this.onCheckKey,
    required this.onFailureHeight,
  });

  final RewriteController rewrite;
  final CorrectionVariantKind defaultVariant;
  final RewriteLayout layout;
  final VoidCallback onCheckKey;
  final ValueChanged<double> onFailureHeight;

  @override
  Widget build(BuildContext context) {
    final flow = rewrite.state;
    final failedProvider = flow.phase == HomeFlowPhase.error
        ? flow.errorProviderName
        : null;
    final duration = AppMotion.of(context, AppMotion.fade);
    return Stack(
      fit: StackFit.expand,
      children: [
        _Fading(
          isShown: failedProvider == null,
          duration: duration,
          child: ResultsRow(
            flow: flow,
            layout: layout,
            defaultVariant: defaultVariant,
            flashIndex: rewrite.flashIndex,
            onApply: rewrite.apply,
            onCopy: rewrite.copy,
            onOpenCorrections: rewrite.openCorrections,
          ),
        ),
        AnimatedSwitcher(
          duration: duration,
          transitionBuilder: AppMotion.fadeOver,
          // The message covers the cards and gets lower together with them.
          layoutBuilder: (panel, leaving) =>
              Stack(fit: StackFit.expand, children: [...leaving, ?panel]),
          child: failedProvider == null
              ? null
              : PassingPart(
                  child: AuthFailurePanel(
                    providerName: failedProvider,
                    message: flow.errorMessage,
                    onCheckKey: onCheckKey,
                    onRetry: rewrite.retry,
                    onHeight: onFailureHeight,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Fades its child out and in again. While nobody can see it, it is not there
/// for the pointer, the keyboard, or a screen reader, but it keeps its state.
class _Fading extends StatelessWidget {
  const _Fading({
    required this.isShown,
    required this.duration,
    required this.child,
  });

  final bool isShown;
  final Duration duration;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: isShown ? 1 : 0),
    duration: duration,
    curve: Curves.ease,
    builder: (context, opacity, child) => Offstage(
      offstage: opacity == 0 && !isShown,
      child: IgnorePointer(
        ignoring: !isShown,
        child: PassingPart(
          isShown: isShown,
          child: Opacity(opacity: opacity, child: child),
        ),
      ),
    ),
    child: child,
  );
}

/// Explains the empty page.
class _EmptyHint extends StatelessWidget {
  const _EmptyHint({required this.shortcut, required this.isHosted});

  final String shortcut;
  final bool isHosted;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 18),
      child: AppKeySentence(
        style: AppTextStyles.dimOf(context),
        textAlign: TextAlign.center,
        isBalanced: true,
        parts: [
          if (isHosted) AppKeySentencePart.words(l10n.misnWelcome),
          AppKeySentencePart.words(l10n.emptyPrimerLead),
          AppKeySentencePart.keys(
            ShortcutFormatter.keysOf(shortcut),
          ),
          AppKeySentencePart.words(l10n.emptyPrimerRewriteTail),
          AppKeySentencePart.words(l10n.emptyPrimerSubtitle),
        ],
      ),
    );
  }
}

/// How high the longest text of a card gets. Measured once for every set of
/// texts and every width.
class _TextHeights {
  Object? _basis;
  double? _height;

  /// Rewritten texts are about as long as the source. A bit of room keeps the
  /// cards from growing once more when these arrive.
  static const double _guess = 1.15;

  /// Null while there is no text to measure.
  double? longestOf(
    BuildContext context,
    HomeFlowState flow,
    RewriteLayout layout,
  ) {
    final source = flow.isProcessing && !flow.hasVariants
        ? flow.run?.text
        : null;
    if (source == null && !flow.hasVariants) return null;
    final basis = (
      source ?? flow.variants,
      layout.textWidth,
      layout.editorFontSize,
    );
    if (basis != _basis) {
      _basis = basis;
      final style = AppTextStyles.bodyOf(context).copyWith(
        fontSize: layout.editorFontSize,
        height: RewriteLayout.textLineHeight,
      );
      double measure(String text) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: layout.textWidth);
        final height = painter.height;
        painter.dispose();
        return height;
      }

      _height = source == null
          ? flow.variants.map((v) => measure(v.text)).reduce(math.max)
          : measure(source) * _guess;
    }
    return _height;
  }
}
