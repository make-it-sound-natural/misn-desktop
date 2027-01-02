import 'package:flutter/foundation.dart';

/// Why a rewrite has failed.
///
/// Native sends the names of these values, see `RewriteFailure.swift`.
enum RewriteFailureReason {
  /// The provider, the model, or the API key is missing.
  setup,

  /// Nobody has chosen the target language yet.
  language,

  /// macOS does not let this app read and write in other apps.
  access,

  /// Nothing is selected, or the other app did not hand it out.
  selection,

  /// The provider has rejected the API key.
  auth,

  /// The Mac has no connection to the internet.
  offline,

  /// A URL loading or CFNetwork error that the app didn't classify as offline.
  network,

  /// Too many requests, or the quota is used up.
  limit,

  /// Nobody is signed in, and this Mac has no trial any more.
  misnSignIn,

  /// The trial or the quota of the account is used up.
  misnQuota,

  /// The text is empty, or MISN cannot read it.
  misnInput,

  /// The text is longer than MISN takes.
  misnLength,

  /// MISN got too many requests in a short time.
  misnRate,

  /// The answer does not have all four styles.
  misnModel,

  /// MISN did not answer. The rewrite may have been counted all the same.
  misnUnavailable,

  /// The user has not accepted the notice for guests yet.
  misnTerms,

  /// The server does not serve guests now.
  misnGuest,

  /// Keychain does not tell who the user is, or a session waits for its
  /// deletion.
  misnKeychain,

  /// Anything else. Only the message says what.
  other;

  /// The reason that native calls [name].
  static RewriteFailureReason fromName(Object? name) =>
      values.asNameMap()[name] ?? other;
}

/// What went wrong with a rewrite.
@immutable
class RewriteFailure {
  /// Creates a failure.
  const RewriteFailure({
    required this.reason,
    this.message = '',
    this.providerName,
  });

  /// Why the rewrite has failed.
  final RewriteFailureReason reason;

  /// What the provider or macOS says, in its own words.
  ///
  /// It can repeat text of the user, so it must not go into a log.
  final String message;

  /// The provider that was asked, by the name that the user knows.
  final String? providerName;
}

/// Thrown when a rewrite has failed.
class RewriteException implements Exception {
  /// Creates the exception.
  const RewriteException(this.failure);

  /// What went wrong.
  final RewriteFailure failure;

  @override
  String toString() => failure.message;
}

/// Thrown when a rewrite was stopped, or when a newer one has taken its place.
///
/// The user knows that already, so there is nothing to tell.
class RewriteCancelledException extends RewriteException {
  /// Creates the exception.
  const RewriteCancelledException()
    : super(const RewriteFailure(reason: RewriteFailureReason.other));
}
