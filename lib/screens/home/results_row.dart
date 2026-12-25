import 'dart:async';
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/screens/home/rewrite_layout.dart';
import 'package:make_it_sound_natural/screens/home/variant_card.dart';
import 'package:make_it_sound_natural/screens/home/variant_card_mode.dart';
import 'package:make_it_sound_natural/screens/home_flow_state.dart';
import 'package:make_it_sound_natural/theme/app_motion.dart';
import 'package:make_it_sound_natural/utils/text_corrections.dart';
import 'package:make_it_sound_natural/widgets/app_scroll_view.dart';

/// The four styles side by side, each in its colour.
///
/// One card may show the corrections of its text. It gets wide then, and the
/// others make room for it.
class ResultsRow extends StatefulWidget {
  /// Creates the row.
  const ResultsRow({
    required this.flow,
    required this.layout,
    required this.defaultVariant,
    required this.flashIndex,
    required this.onApply,
    required this.onCopy,
    required this.onOpenCorrections,
    super.key,
  });

  /// The results, and what has become of them.
  final HomeFlowState flow;

  /// The sizes of the page right now.
  final RewriteLayout layout;

  /// The style that the shortcut pastes.
  final CorrectionVariantKind defaultVariant;

  /// The variant that the user has applied a moment ago.
  final int? flashIndex;

  /// Puts a variant into the other app.
  final ValueChanged<int> onApply;

  /// Copies a variant.
  final ValueChanged<int> onCopy;

  /// Opens the corrections of a variant, null goes back to all cards.
  final ValueChanged<int?> onOpenCorrections;

  @override
  State<ResultsRow> createState() => _ResultsRowState();
}

class _ResultsRowState extends State<ResultsRow>
    with SingleTickerProviderStateMixin {
  static const List<CorrectionVariantKind> _kinds =
      CorrectionVariantKind.values;

  late final AnimationController _moving = AnimationController(
    vsync: this,
    duration: AppMotion.open,
    value: 1,
  );
  late List<_Shape> _from = _shapes;
  late CorrectionVariantKind? _opened = _openedIn(widget.flow);

  late List<TextCorrections> _corrections = _correctionsIn(widget.flow);

  late final List<AppScrollController> _scrolls = [
    for (final kind in _kinds)
      AppScrollController()..addListener(() => _scrollTogether(kind.index)),
  ];
  bool _isFollowing = false;

  /// The cards in which text is selected: one, or none.
  final Set<CorrectionVariantKind> _selected = {};

  @override
  void didUpdateWidget(ResultsRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    final flow = widget.flow;
    final hasNewTexts = !identical(flow.variants, oldWidget.flow.variants);
    // Nothing is selected in them, and nobody says so.
    if (hasNewTexts) _selected.clear();
    if (hasNewTexts || flow.sourceText != oldWidget.flow.sourceText) {
      _corrections = _correctionsIn(flow);
    }
    final opened = _openedIn(flow);
    if (opened != _opened) {
      _from = _shapesNow;
      _opened = opened;
      _move();
    }
  }

  @override
  void dispose() {
    _moving.dispose();
    for (final scroll in _scrolls) {
      scroll.dispose();
    }
    super.dispose();
  }

  static CorrectionVariantKind? _openedIn(HomeFlowState flow) =>
      switch (flow.openedIndex) {
        null => null,
        final index => flow.variants[index].kind,
      };

  static List<TextCorrections> _correctionsIn(HomeFlowState flow) => [
    for (final variant in flow.variants)
      TextCorrections.between(flow.sourceText, variant.text),
  ];

  // ------------------------------------------------------------- the widths

  VariantCardMode _modeOf(CorrectionVariantKind kind) => _opened == null
      ? VariantCardMode.four
      : _opened == kind
      ? VariantCardMode.open
      : VariantCardMode.slim;

  /// Where the cards go.
  List<_Shape> get _shapes => [
    for (final kind in _kinds) _Shape.of(_modeOf(kind)),
  ];

  /// Where the cards are on their way there.
  List<_Shape> get _shapesNow {
    final share = AppMotion.curve.transform(_moving.value);
    final to = _shapes;
    return [
      for (final (i, from) in _from.indexed) _Shape.lerp(from, to[i], share),
    ];
  }

  void _move() {
    if (AppMotion.isReduced(context)) {
      _moving.value = 1;
    } else {
      unawaited(_moving.forward(from: 0));
    }
  }

  // ----------------------------------------------------------- the scrolling

  /// The texts say the same, so they scroll together: all of them come to the
  /// same share of their way.
  void _scrollTogether(int index) {
    final position = _scrolls[index].position;
    if (_isFollowing || position.maxScrollExtent <= 0) return;
    final share = (position.pixels / position.maxScrollExtent).clamp(0.0, 1.0);
    _isFollowing = true;
    for (final (i, other) in _scrolls.indexed) {
      if (i == index || !other.hasClients) continue;
      other.jumpTo(share * other.position.maxScrollExtent);
    }
    _isFollowing = false;
  }

  @override
  Widget build(BuildContext context) {
    final layout = widget.layout;
    return AnimatedBuilder(
      animation: _moving,
      builder: (context, _) {
        var start = 0.0;
        final cards = <Widget>[];
        for (final (i, shape) in _shapesNow.indexed) {
          final width = layout.widthOf(open: shape.open, slim: shape.slim);
          cards.add(
            PositionedDirectional(
              start: start,
              top: 0,
              bottom: 0,
              width: width,
              child: _buildCard(_kinds[i], slimness: shape.slim),
            ),
          );
          start += width + RewriteLayout.gap;
        }
        // The tag of a card stands on its upper edge.
        return Stack(clipBehavior: Clip.none, children: cards);
      },
    );
  }

  Widget _buildCard(CorrectionVariantKind kind, {required double slimness}) {
    final flow = widget.flow;
    final index = flow.indexOf(kind);
    void withIndex(ValueChanged<int> act) {
      if (index != null) act(index);
    }

    return VariantCard(
      kind: kind,
      layout: widget.layout,
      mode: _modeOf(kind),
      slimness: slimness,
      text: index == null ? null : flow.variants[index].text,
      corrections: index == null ? null : _corrections[index],
      isWaiting: index == null && flow.isProcessing,
      isMissing: index == null && !flow.isProcessing && flow.hasVariants,
      isBusy: flow.isProcessing,
      isSelected: index != null && flow.selectedIndex == index,
      isApplied: index != null && flow.appliedIndex == index,
      isDefault: widget.defaultVariant == kind,
      hasFlash: index != null && widget.flashIndex == index,
      scroll: _scrolls[kind.index],
      hasSelection: () => _selected.isNotEmpty,
      onSelected: (isSelected) =>
          isSelected ? _selected.add(kind) : _selected.remove(kind),
      onApply: () => withIndex(widget.onApply),
      onCopy: () => withIndex(widget.onCopy),
      onOpen: () => withIndex(widget.onOpenCorrections),
      onClose: () => widget.onOpenCorrections(null),
    );
  }
}

/// How much a card is open, and how much it is slim. Between two shapes all
/// four cards together stay as wide as the row.
@immutable
class _Shape {
  const _Shape({required this.open, required this.slim});

  factory _Shape.of(VariantCardMode mode) => _Shape(
    open: mode == VariantCardMode.open ? 1 : 0,
    slim: mode == VariantCardMode.slim ? 1 : 0,
  );

  factory _Shape.lerp(_Shape a, _Shape b, double t) => _Shape(
    open: lerpDouble(a.open, b.open, t)!,
    slim: lerpDouble(a.slim, b.slim, t)!,
  );

  final double open;
  final double slim;
}
