import 'package:flutter/foundation.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';

/// Phase of the Home correction flow.
enum HomeFlowPhase {
  /// No generated variants are available and no generation is running.
  empty,

  /// Variant generation is running.
  processing,

  /// Generated variants are available.
  variants,

  /// The active provider rejected the API key.
  error,
}

/// Who has started a rewrite.
enum RewriteStarter {
  /// The user, with the button in the window.
  window,

  /// The global shortcut, in another app.
  shortcut,
}

/// The rewrite that is going on.
@immutable
class RunningRewrite {
  /// Creates a run.
  const RunningRewrite({required this.text, required this.starter});

  /// The text that is being rewritten.
  final String text;

  /// Who has started it.
  final RewriteStarter starter;
}

/// The provider that has rejected the API key, and what it said.
typedef _RefusedKey = ({String providerName, String message});

/// Immutable state machine for the Home correction flow.
@immutable
class HomeFlowState {
  const HomeFlowState._({
    required this.phase,
    required this.variants,
    required this.selectedIndex,
    this.appliedIndex,
    this.sourceText = '',
    this.run,
    int? openedIndex,
    _RefusedKey? refusedKey,
  }) : _openedIndex = openedIndex,
       _refusedKey = refusedKey;

  /// Empty initial state.
  const HomeFlowState.empty()
    : this._(
        phase: HomeFlowPhase.empty,
        variants: const [],
        selectedIndex: null,
      );

  /// Current flow phase.
  final HomeFlowPhase phase;

  /// Generated variants currently shown by the Home screen.
  final List<CorrectionVariant> variants;

  /// Highlighted variant index, if any.
  ///
  /// After a run this is the preferred tone, which is merely pre-selected.
  /// See [appliedIndex] for what the user has got in the other app.
  final int? selectedIndex;

  /// The variant that stands in the other app, as far as we know.
  ///
  /// Only a paste that the native side has reported may set it, because the
  /// card says "Applied". Choosing another card does not change what stands
  /// there.
  final int? appliedIndex;

  /// The text behind [variants]. Their corrections are found against it, so
  /// it stays when the user goes on typing in the source field.
  final String sourceText;

  /// The rewrite that is going on, or null.
  final RunningRewrite? run;

  /// Also kept while the next run goes on, which can be cancelled.
  final _RefusedKey? _refusedKey;

  _RefusedKey? get _shownRefusal =>
      phase == HomeFlowPhase.error ? _refusedKey : null;

  /// Display name of the provider that rejected the API key, if any.
  String? get errorProviderName => _shownRefusal?.providerName;

  /// What that provider said, in its own words.
  String get errorMessage => _shownRefusal?.message ?? '';

  final int? _openedIndex;

  /// The variant whose corrections are open, or null when all of them stand
  /// side by side.
  int? get openedIndex => hasVariants ? _openedIndex : null;

  /// Whether variant generation is currently running.
  bool get isProcessing => phase == HomeFlowPhase.processing;

  /// Whether generated variants are available.
  bool get hasVariants => variants.isNotEmpty;

  /// Where the variant in the style [kind] is, or null when the model has left
  /// that style out.
  int? indexOf(CorrectionVariantKind kind) {
    final index = variants.indexWhere((variant) => variant.kind == kind);
    return index == -1 ? null : index;
  }

  /// Moves into processing while preserving any visible variants.
  HomeFlowState startProcessing({
    String text = '',
    RewriteStarter starter = RewriteStarter.window,
  }) => HomeFlowState._(
    phase: HomeFlowPhase.processing,
    variants: variants,
    selectedIndex: selectedIndex,
    appliedIndex: appliedIndex,
    openedIndex: _openedIndex,
    sourceText: sourceText,
    run: RunningRewrite(text: text, starter: starter),
    refusedKey: _refusedKey,
  );

  /// Leaves processing after a cancellation and restores the previous display
  /// state.
  ///
  /// An error state survives that: its banner is what explains why no variants
  /// are on screen.
  HomeFlowState stopProcessing() => _endProcessing(_refusedKey);

  /// Leaves processing after a failure that has a reason of its own. The run
  /// has asked the provider anew, so an older refusal says nothing any more.
  HomeFlowState failProcessing() => _endProcessing(null);

  HomeFlowState _endProcessing(_RefusedKey? refusedKey) {
    if (!isProcessing) return this;
    return HomeFlowState._(
      phase: hasVariants
          ? HomeFlowPhase.variants
          : refusedKey == null
          ? HomeFlowPhase.empty
          : HomeFlowPhase.error,
      variants: variants,
      selectedIndex: selectedIndex,
      appliedIndex: appliedIndex,
      openedIndex: _openedIndex,
      sourceText: sourceText,
      refusedKey: refusedKey,
    );
  }

  /// Enters the auth-failure state, replacing any visible variants.
  HomeFlowState failWithAuthFailure({
    required String providerName,
    String message = '',
  }) => HomeFlowState._(
    phase: HomeFlowPhase.error,
    variants: const [],
    selectedIndex: null,
    openedIndex: _openedIndex,
    sourceText: run?.text ?? sourceText,
    refusedKey: (providerName: providerName, message: message),
  );

  /// Replaces the visible variants and selected index. Corrections that were
  /// open stay open, for the variant that is selected now.
  HomeFlowState withVariants(
    List<CorrectionVariant> nextVariants, {
    int? selectedIndex,
  }) {
    if (nextVariants.isEmpty) return const HomeFlowState.empty();
    final copiedVariants = List<CorrectionVariant>.unmodifiable(nextVariants);
    final selected = _validIndex(selectedIndex, copiedVariants)
        ? selectedIndex
        : null;
    return HomeFlowState._(
      phase: HomeFlowPhase.variants,
      variants: copiedVariants,
      selectedIndex: selected,
      openedIndex: _openedIndex == null ? null : selected ?? 0,
      sourceText: run?.text ?? sourceText,
    );
  }

  /// Clears selection while preserving variants and phase.
  HomeFlowState clearSelection() {
    if (selectedIndex == null && appliedIndex == null) return this;
    return _with(selected: null, applied: null, opened: _openedIndex);
  }

  /// Highlights the variant that the user has picked and applied.
  ///
  /// [applied] must reflect what the native side actually did: only a
  /// replacement that really reached the other application may claim the
  /// "Applied" state.
  HomeFlowState selectVariant(int index, {required bool applied}) {
    if (!_validIndex(index, variants)) return this;
    return _with(
      selected: index,
      applied: applied ? index : null,
      opened: _openedIndex == null ? null : index,
    );
  }

  /// Highlights another variant and leaves the other app as it is.
  HomeFlowState chooseVariant(int index) {
    if (!_validIndex(index, variants)) return this;
    return _with(
      selected: index,
      applied: appliedIndex,
      opened: _openedIndex == null ? null : index,
    );
  }

  /// Records which variant stands in the other app now. Null means that none
  /// does, as far as we know.
  HomeFlowState markApplied(int? index) {
    if (index != null && !_validIndex(index, variants)) return this;
    return _with(
      selected: selectedIndex,
      applied: index,
      opened: _openedIndex,
    );
  }

  /// Opens the corrections of a variant, which highlights it as well. Null
  /// goes back to all variants side by side.
  HomeFlowState openCorrections(int? index) {
    if (index != null && !_validIndex(index, variants)) return this;
    return _with(
      selected: index ?? selectedIndex,
      applied: appliedIndex,
      opened: index,
    );
  }

  HomeFlowState _with({
    required int? selected,
    required int? applied,
    required int? opened,
  }) => HomeFlowState._(
    phase: phase,
    variants: variants,
    selectedIndex: selected,
    appliedIndex: applied,
    openedIndex: opened,
    sourceText: sourceText,
    run: run,
    refusedKey: _refusedKey,
  );

  static bool _validIndex(int? index, List<CorrectionVariant> variants) {
    return index != null && index >= 0 && index < variants.length;
  }
}
