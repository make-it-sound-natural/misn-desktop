/// The route explicitly selected for rewrites.
enum ProcessingMode {
  /// No route selected yet.
  undecided,

  /// Direct requests with the user's own key.
  byok,

  /// Requests through MISN, as a guest or with an account.
  misn,
}
