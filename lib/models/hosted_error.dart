/// What has gone wrong with the account or with the connection to MISN.
///
/// Native sends the names of these values, see `HostedError` in
/// `HostedClient.swift`. Only [timeout] begins in Dart.
enum HostedError {
  /// The server does not accept the token any more.
  unauthorized,

  /// MISN did not answer, or not as expected.
  unavailable,

  /// Keychain did not read or save the session.
  keychain,

  /// The session could not be deleted from Keychain.
  deletion,

  /// The session is gone from this Mac, but the server did not confirm the
  /// sign-out.
  unconfirmed,

  /// The server does not serve guests now.
  guest,

  /// The user did not finish the sign-in in the browser in time.
  timeout,
}
