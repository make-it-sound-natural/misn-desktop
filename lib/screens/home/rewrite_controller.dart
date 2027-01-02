import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/constants/shortcut_status.dart';
import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/style_taken.dart';
import 'package:make_it_sound_natural/screens/home/home_news.dart';
import 'package:make_it_sound_natural/screens/home/home_settings.dart';
import 'package:make_it_sound_natural/screens/home_flow_state.dart';
import 'package:make_it_sound_natural/services/openai_service.dart';
import 'package:make_it_sound_natural/services/shortcut_service.dart';
import 'package:make_it_sound_natural/utils/logger.dart';

/// One of the variants of a run.
typedef _Choice = ({List<CorrectionVariant> variants, int index});

/// Runs the rewrites of the main screen and knows what has become of them.
///
/// One rewrite goes on at a time. The user starts it here or, in another app,
/// with the global shortcut. Both kinds show in the window, and both can be
/// stopped there.
class RewriteController extends ChangeNotifier {
  /// Creates the controller. It hears nothing before [start].
  RewriteController({
    required HomeSettings settings,
    required TextEditingController source,
    required void Function(HomeNews news) onNews,
  }) : _settings = settings,
       _source = source,
       _onNews = onNews;

  /// How long a card shows that the user has just applied it.
  static const Duration flashTime = Duration(milliseconds: 400);

  final HomeSettings _settings;
  final TextEditingController _source;
  final void Function(HomeNews news) _onNews;
  final OpenAIService _openAIService = OpenAIService();
  final ShortcutService _shortcutService = ShortcutService();
  final Logger _log = getLogger('HomeScreen');
  final List<StreamSubscription<void>> _subscriptions = [];

  HomeFlowState _state = const HomeFlowState.empty();
  bool _isDisposed = false;

  /// Counts the runs. The answer of a run that is not the last one any more
  /// is thrown away.
  int _run = 0;
  int? _route;

  void _checkRoute() {
    final generation = _shortcutService.account?.generation;
    if (_route == generation) return;
    _route = generation;
    _run++;
    _paste++;
    _wanted = null;
    _capturedText = '';
    if (_state.isProcessing) _show(_state.stopProcessing());
    unawaited(_settings.refresh());
  }

  /// Counts what was put into the other app, for the same reason.
  int _paste = 0;

  /// The variant that belongs into the other app. One goes there at a time,
  /// because each takes the place of the one before.
  _Choice? _wanted;
  bool _isApplying = false;

  /// The text of the last run, also of one that has brought no results.
  String _lastText = '';

  /// The text that the shortcut has taken last.
  String _capturedText = '';

  /// What a shortcut has put into the source field last. Any other text there
  /// is the user's own.
  String _shortcutText = '';

  /// The user's own text that a shortcut has replaced.
  String? _draft;

  /// Done when the last result of the shortcut is on screen. The report about
  /// its paste has to wait for it.
  Future<void> _resultShown = Future<void>.value();

  Timer? _flashTimer;
  int? _flashIndex;
  bool _isWritingOn = false;

  /// The results, the run that goes on, and what is chosen.
  HomeFlowState get state => _state;

  /// Whether the user has typed something since the last results came.
  bool get isWritingOn => _isWritingOn;

  /// Whether [restoreDraft] has a text to bring back.
  bool get hasDraft => _draft != null;

  /// The variant that the user has applied a moment ago.
  int? get flashIndex => _flashIndex;

  /// Listens to the shortcut and shows what it did before the screen was
  /// there.
  void start() {
    assert(_subscriptions.isEmpty, 'The controller has been started already');
    final service = _shortcutService;
    _route = service.account?.generation;
    service.account?.addListener(_checkRoute);
    _subscriptions.addAll([
      service.textCapturedStream.listen(_showRunOfShortcut),
      service.variantsGeneratedStream.listen(_showResultOfShortcut),
      service.statusStream.listen(_handleStatus),
      service.failureStream.listen(_handleFailure),
      service.rewriteCancelledStream.listen((_) => _handleStopped()),
      service.styleTakenStream.listen(_handleStyleTaken),
      service.screenshotSkippedStream.listen(
        (reason) => _tell(ScreenshotSkipped(reason)),
      ),
      service.notEditableStream.listen((_) => _tell(const TextNotEditable())),
      service.openSettingsStream.listen(
        (_) => _tell(const SettingsRequested()),
      ),
    ]);
    _capturedText = service.lastCapturedText ?? '';
    if (_capturedText.isNotEmpty) {
      _source.text = _capturedText;
      _shortcutText = _capturedText;
    }
    final variants = service.lastVariants ?? '';
    if (variants.isNotEmpty) _showResultOfShortcut(variants);
  }

  /// Must hear of everything that the user types in the window.
  void noteTyping() => _isWritingOn = true;

  /// Puts the text back that the user had in the source field before a
  /// shortcut has replaced it. What the user has written there since becomes
  /// the draft.
  void restoreDraft() {
    final draft = _draft;
    if (draft == null) return;
    _draft = null;
    _keepDraft(draft);
    _source.text = draft;
    noteTyping();
    notifyListeners();
  }

  /// Rewrites the text of the source field, or stops the run that goes on.
  Future<void> toggle() async {
    if (_state.isProcessing) {
      cancel();
      return;
    }
    final text = _source.text.trim();
    if (text.isEmpty) return;
    final account = _shortcutService.account;
    final generation = account?.generation;
    if (account != null && !account.ready) return;
    if (account != null && account.hosted) {
      // The native side knows best who may rewrite and what is left.
      await _rewrite(text);
      return;
    }
    if (_settings.setup == ProviderSetup.checking) await _settings.checked;
    if (account?.generation != generation || account?.ready == false) return;
    if (_isDisposed || _state.isProcessing) return;
    if (_settings.setup != ProviderSetup.ready) {
      _tell(const SetupNeeded());
      return;
    }
    await _rewrite(text);
  }

  /// Rewrites the text of the last run again.
  Future<void> retry() async {
    if (_state.isProcessing) return;
    if (_lastText.isNotEmpty) _source.text = _lastText;
    await toggle();
  }

  /// Stops the run that goes on, whoever has started it. The screen shows
  /// what it had before.
  void cancel() {
    if (!_state.isProcessing) return;
    _run++;
    unawaited(_shortcutService.cancelRewrite());
    _show(_state.stopProcessing());
    _tell(const RunCancelled());
  }

  Future<void> _rewrite(String text) async {
    final run = ++_run;
    final account = _shortcutService.account;
    final generation = account?.generation;
    final hosted = account?.hosted ?? false;
    final startedAt = DateTime.now().toUtc();
    _lastText = text;
    _tell(const RunStarted());
    _show(_state.startProcessing(text: text));
    try {
      final variants = await _openAIService.generateVariants(text);
      if (run != _run || generation != account?.generation) return;
      final selected = await _settings.preferredVariantIndex(variants);
      if (run != _run || generation != account?.generation) return;
      _showResults(_state, variants, selected);
    } on RewriteCancelledException {
      // A newer run has taken its place, or somebody has stopped it.
      if (run == _run) _show(_state.stopProcessing());
    } on RewriteException catch (error) {
      _log.warning('Rewrite failed: ${error.failure.reason.name}', error);
      if (run != _run || generation != account?.generation) return;
      final rejected = hosted
          ? null
          : switch (error.failure) {
              // The user may have turned to another provider meanwhile.
              RewriteFailure(
                reason: RewriteFailureReason.auth,
                :final providerName?,
                :final message,
              ) =>
                (providerName: providerName, message: message),
              _ => await _settings.authFailureSince(startedAt),
            };
      if (run != _run || generation != account?.generation) return;
      if (rejected == null) {
        _show(_state.failProcessing());
        _tell(
          error.failure.reason == RewriteFailureReason.setup
              ? const SetupNeeded()
              : RunFailed(error.failure),
        );
      } else {
        _show(
          _state.failWithAuthFailure(
            providerName: rejected.providerName,
            message: rejected.message,
          ),
        );
      }
    }
  }

  // ------------------------------------------------------------ the shortcut

  void _showRunOfShortcut(String text) {
    _run++;
    _capturedText = text;
    _lastText = text;
    if (_shortcutService.account?.hosted ?? false) _keepDraft(text);
    _source.text = text;
    _shortcutText = text;
    _tell(const RunStarted());
    _show(
      _state.startProcessing(text: text, starter: RewriteStarter.shortcut),
    );
  }

  /// Remembers the text that [next] is about to replace. It stays in memory
  /// only.
  void _keepDraft(String next) {
    final text = _source.text;
    if (text.trim().isEmpty || text == _shortcutText || text == next) return;
    _draft = text;
  }

  void _showResultOfShortcut(String content) {
    final run = ++_run;
    final variants = _openAIService.parseVariants(content);
    if (variants.isEmpty) return;
    _resultShown = _settings.preferredVariantIndex(variants).then((selected) {
      if (run != _run) return;
      final state = _state.run?.starter == RewriteStarter.shortcut
          ? _state
          : _state.startProcessing(
              text: _capturedText,
              starter: RewriteStarter.shortcut,
            );
      _showResults(state, variants, selected);
    });
  }

  void _showResults(
    HomeFlowState state,
    List<CorrectionVariant> variants,
    int selected,
  ) {
    _isWritingOn = false;
    _show(state.withVariants(variants, selectedIndex: selected));
  }

  Future<void> _handleStatus(ShortcutStatus status) async {
    await _resultShown;
    if (_isDisposed) return;
    switch (status) {
      case ShortcutStatus.success:
        // The shortcut has pasted the default style. The card has to say so
        // and not offer to apply it a second time.
        final pasted = _state.selectedIndex;
        if (pasted == null) return;
        _paste++;
        _show(_state.selectVariant(pasted, applied: true));
      case ShortcutStatus.windowChanged:
        _paste++;
        _show(_state.clearSelection());
        _tell(const ResultNotPasted());
      case ShortcutStatus.contextReplaced:
        _tell(const ContextTaken(isAppended: false));
      case ShortcutStatus.contextAppended:
        _tell(const ContextTaken(isAppended: true));
      case ShortcutStatus.notEditable:
        // It comes through a stream of its own.
        break;
    }
  }

  /// Tells why a shortcut has failed. If that was a rewrite, its end has been
  /// reported before. Another one may still go on.
  void _handleFailure(RewriteFailure failure) {
    _tell(
      failure.reason == RewriteFailureReason.setup
          ? const SetupNeeded()
          : RunFailed(failure),
    );
  }

  /// A run of the shortcut has ended without a result. When the user stops it
  /// here, [cancel] has ended it already. So this one has failed, or another
  /// press of a shortcut has stopped it. If there is a reason, it comes later.
  void _handleStopped() {
    if (_state.run?.starter != RewriteStarter.shortcut) return;
    _run++;
    _show(_state.failProcessing());
  }

  /// The user has taken another style in the bubble.
  void _handleStyleTaken(StyleTaken taken) {
    final index = _state.variants.indexWhere((v) => v.kind == taken.kind);
    if (index == -1) return;
    if (!taken.isReplaced) {
      _show(_state.chooseVariant(index));
      return;
    }
    _paste++;
    _show(_state.selectVariant(index, applied: true));
  }

  // -------------------------------------------------------------- the results

  /// Highlights a variant without applying it.
  void choose(int index) => _show(_state.chooseVariant(index));

  /// Highlights the variant that stands [steps] beside the chosen one, or
  /// beside the default one when none is chosen.
  void chooseBeside(int steps) {
    final count = _state.variants.length;
    if (count == 0) return;
    final from = _state.selectedIndex ?? defaultIndex ?? 0;
    choose((from + steps) % count);
  }

  /// Opens the corrections of a variant, null closes them.
  void openCorrections(int? index) => _show(_state.openCorrections(index));

  /// The variant of the style that the shortcut pastes.
  int? get defaultIndex => _state.indexOf(_settings.defaultVariant);

  /// Applies the highlighted variant, or the default one when none is.
  void applyChosen() {
    final index = _state.selectedIndex ?? defaultIndex;
    if (index != null) unawaited(apply(index));
  }

  /// Whether the shortcut has taken another text than the one behind the
  /// results. The native side replaces what it has pasted for that text, so
  /// none of these variants may go there. Before the first shortcut there is
  /// nothing to replace, and the native side knows that.
  bool get _isOfAnotherText =>
      _capturedText.isNotEmpty &&
      _state.sourceText.trim() != _capturedText.trim();

  /// Copies a variant and puts it into the other app in the place of what the
  /// shortcut has pasted there. A variant of another text is only copied. While
  /// a run goes on, its old results only wait.
  Future<void> apply(int index) async {
    if (_state.isProcessing || index >= _state.variants.length) return;
    _flash(index);
    _show(_state.chooseVariant(index));
    _wanted = (variants: _state.variants, index: index);
    if (_isApplying) return;
    _isApplying = true;
    try {
      for (var choice = _wanted; choice != null; choice = _wanted) {
        if (!_canApply(choice)) break;
        await _applyNow(choice);
      }
    } finally {
      _isApplying = false;
      _wanted = null;
    }
  }

  /// New results, and a run that goes on, leave nothing of an older choice.
  bool _canApply(_Choice choice) =>
      !_isDisposed &&
      !_state.isProcessing &&
      identical(choice.variants, _state.variants);

  Future<void> _applyNow(_Choice choice) async {
    final (:variants, :index) = choice;
    final variant = variants[index];
    final paste = ++_paste;
    unawaited(Clipboard.setData(ClipboardData(text: variant.text)));
    final isReplaced =
        !_isOfAnotherText &&
        await _shortcutService.replaceTextInOriginalApp(variant.text);
    // The user has chosen another one meanwhile. A second click on the same
    // one changes nothing.
    if (_wanted != choice) return;
    _wanted = null;
    // Newer results, or something else that was pasted meanwhile, know better
    // what stands in the other app.
    if (_isDisposed || paste != _paste) return;
    if (!identical(variants, _state.variants)) return;
    _show(_state.markApplied(isReplaced ? index : null));
    _tell(VariantApplied(variant, isReplaced: isReplaced));
  }

  /// Copies a variant and changes nothing else.
  void copy(int index) {
    final text = _state.variants[index].text;
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    _tell(const VariantCopied());
  }

  void _flash(int index) {
    _flashIndex = index;
    _flashTimer?.cancel();
    _flashTimer = Timer(flashTime, () {
      _flashIndex = null;
      notifyListeners();
    });
  }

  void _show(HomeFlowState state) {
    if (_isDisposed || identical(state, _state)) return;
    _state = state;
    notifyListeners();
  }

  void _tell(HomeNews news) {
    if (!_isDisposed) _onNews(news);
  }

  @override
  void dispose() {
    _shortcutService.account?.removeListener(_checkRoute);
    _isDisposed = true;
    _run++;
    _flashTimer?.cancel();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
