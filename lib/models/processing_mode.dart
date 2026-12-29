/// The route explicitly selected for rewrites.
enum ProcessingMode {
  /// No route selected yet.
  undecided,

  /// Direct requests with the user's own key.
  byok,

  /// Authenticated requests using the MISN account.
  misn,
}
