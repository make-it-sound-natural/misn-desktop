import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';

/// Something that has happened and that the main screen tells the user.
sealed class HomeNews {
  const HomeNews();
}

/// A run has begun. What an older message says is over.
class RunStarted extends HomeNews {
  /// Creates the news.
  const RunStarted();
}

/// The user has stopped a run.
class RunCancelled extends HomeNews {
  /// Creates the news.
  const RunCancelled();
}

/// A run has ended without a result, or one could not begin.
class RunFailed extends HomeNews {
  /// Creates the news.
  const RunFailed(this.failure);

  /// What went wrong.
  final RewriteFailure failure;
}

/// The shortcut has a result, but another window had come to the front, so
/// nothing was pasted.
class ResultNotPasted extends HomeNews {
  /// Creates the news.
  const ResultNotPasted();
}

/// The user has applied a variant.
class VariantApplied extends HomeNews {
  /// Creates the news.
  const VariantApplied(this.variant, {required this.isReplaced});

  /// What was applied.
  final CorrectionVariant variant;

  /// Whether it stands in the other app now. Otherwise it was only copied.
  final bool isReplaced;
}

/// The user has copied a variant.
class VariantCopied extends HomeNews {
  /// Creates the news.
  const VariantCopied();
}

/// A shortcut has put the selected text into the context field.
class ContextTaken extends HomeNews {
  /// Creates the news.
  const ContextTaken({required this.isAppended});

  /// Whether the text was added below the old context.
  final bool isAppended;
}

/// The shortcut was pressed where no text can be changed.
class TextNotEditable extends HomeNews {
  /// Creates the news.
  const TextNotEditable();
}

/// The settings are wanted: from the menu of the app, or because nothing can be
/// rewritten before a provider is set up.
class SettingsRequested extends HomeNews {
  /// Creates the news.
  const SettingsRequested({required this.isFromOutside});

  /// Whether another app may be in front, so that the window has to come
  /// forward.
  final bool isFromOutside;
}
