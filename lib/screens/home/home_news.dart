import 'package:make_it_sound_natural/models/correction_variant.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';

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

/// The shortcut has pasted a result, but the model did not see the screenshot
/// that the user wants to send.
class ScreenshotSkipped extends HomeNews {
  /// Creates the news.
  const ScreenshotSkipped(this.reason);

  /// Why there was none.
  final ScreenshotSkipReason reason;
}

/// A sign-in in the browser has brought a session.
class SignedIn extends HomeNews {
  /// Creates the news.
  const SignedIn();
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

/// Nothing can be rewritten before the user has set up a provider.
class SetupNeeded extends HomeNews {
  /// Creates the news.
  const SetupNeeded();
}

/// The user wants the settings, for example from the menu of the app.
class SettingsRequested extends HomeNews {
  /// Creates the news.
  const SettingsRequested();
}
