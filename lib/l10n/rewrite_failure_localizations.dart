import 'package:make_it_sound_natural/l10n/gen/app_localizations.dart';
import 'package:make_it_sound_natural/models/rewrite_failure.dart';
import 'package:make_it_sound_natural/models/screenshot_skip_reason.dart';

/// Says in the language of the app what went wrong with a rewrite.
extension RewriteFailureLocalizations on AppLocalizations {
  /// The reason of [failure], written to stand after [errorLabel].
  ///
  /// When only the provider knows the reason, it speaks for itself.
  String rewriteFailureText(RewriteFailure failure) {
    return switch (failure.reason) {
      RewriteFailureReason.setup => rewriteFailureSetup,
      RewriteFailureReason.language => rewriteFailureLanguage,
      RewriteFailureReason.access => rewriteFailureAccess,
      RewriteFailureReason.selection => rewriteFailureSelection,
      RewriteFailureReason.auth => rewriteFailureAuth,
      RewriteFailureReason.offline => rewriteFailureOffline,
      RewriteFailureReason.network => rewriteFailureNetwork,
      RewriteFailureReason.limit => rewriteFailureLimit,
      RewriteFailureReason.misnSignIn => misnSignIn,
      RewriteFailureReason.misnQuota => misnQuota,
      RewriteFailureReason.misnInput => misnInput,
      RewriteFailureReason.misnLength => misnLength,
      RewriteFailureReason.misnRate => misnRate,
      RewriteFailureReason.misnModel => misnModel,
      RewriteFailureReason.misnUnavailable => misnUnavailable,
      RewriteFailureReason.misnTerms => misnTerms,
      RewriteFailureReason.misnGuest => misnGuest,
      RewriteFailureReason.misnKeychain => misnSessionError,
      RewriteFailureReason.other =>
        failure.message.trim().isEmpty ? rewriteFailureOther : failure.message,
    };
  }

  /// A whole message for a rewrite that has worked, but without a screenshot.
  String screenshotSkippedText(ScreenshotSkipReason reason) {
    return switch (reason) {
      ScreenshotSkipReason.unsupported => screenshotSkippedUnsupported,
      ScreenshotSkipReason.permission => screenshotSkippedPermission,
      ScreenshotSkipReason.window => screenshotSkippedWindow,
      ScreenshotSkipReason.failed => screenshotSkippedFailed,
    };
  }
}
