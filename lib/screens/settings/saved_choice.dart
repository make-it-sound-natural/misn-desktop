import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:make_it_sound_natural/utils/logger.dart';
import 'package:make_it_sound_natural/widgets/app_toast.dart';

/// Reads the value of a setting and saves another one, for a row that shows a
/// few of them to choose from.
///
/// A choice counts when it is saved. Until then the row shows the old one and
/// takes no other. A red message says when it could not be saved.
class SavedChoice<T extends Object> extends StatefulWidget {
  /// Hands the saved value to [builder].
  const SavedChoice({
    required this.name,
    required this.read,
    required this.save,
    required this.failure,
    required this.builder,
    super.key,
    this.takesEarlyChoice = false,
  });

  /// What the log calls the setting. No other one has the same name.
  final String name;

  /// Reads the saved value. Asked only once.
  final Future<T> Function() read;

  /// Saves another value, wherever it is needed.
  final Future<void> Function(T value) save;

  /// What the user is told when a value could not be saved.
  final String failure;

  /// Whether something can be chosen before the saved value is known.
  final bool takesEarlyChoice;

  /// Shows the row. The saved value is null before it is known, and `onChosen`
  /// is null as long as nothing can be chosen.
  final Widget Function(
    BuildContext context,
    T? saved,
    ValueChanged<T>? onChosen,
  )
  builder;

  @override
  State<SavedChoice<T>> createState() => _SavedChoiceState<T>();
}

class _SavedChoiceState<T extends Object> extends State<SavedChoice<T>> {
  static final Logger _log = getLogger('SavedChoice');

  T? _saved;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final value = await widget.read();
    // A choice that was quicker than this is newer.
    if (mounted) setState(() => _saved ??= value);
  }

  /// A row can ask the user something first. The answer also counts when the
  /// page has gone meanwhile.
  Future<void> _choose(T value) async {
    if (mounted) setState(() => _isSaving = true);
    try {
      await widget.save(value);
      if (!mounted) return;
      setState(() => _saved = value);
      dismissAppToast(subject: widget.name);
    } on Exception catch (error, stackTrace) {
      _log.warning('Could not save ${widget.name}', error, stackTrace);
      if (!mounted) return;
      showAppToast(
        context,
        widget.failure,
        kind: AppToastKind.error,
        subject: widget.name,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isKnown = _saved != null || widget.takesEarlyChoice;
    return widget.builder(
      context,
      _saved,
      isKnown && !_isSaving ? (value) => unawaited(_choose(value)) : null,
    );
  }
}
