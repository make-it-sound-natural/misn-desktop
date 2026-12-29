import Foundation

/// Why a shortcut or a rewrite has failed. Dart reads the raw value, see
/// `lib/models/rewrite_failure.dart`.
enum RewriteFailureReason: String {
    /// The provider, the model, or the API key is missing.
    case setup
    /// Nobody has chosen the target language yet.
    case language
    /// macOS does not let this app read and write in other apps.
    case access
    /// Nothing is selected, or the other app did not hand it out.
    case selection
    /// The cursor is in no field that takes text. Only the bubble says it: Dart
    /// hears of it through `onNotEditable` and has no such value.
    case notEditable
    /// The provider has rejected the API key.
    case auth
    /// The Mac has no connection to the internet.
    case offline
    /// A URL loading or CFNetwork error that the app didn't classify as
    /// offline.
    case network
    /// Too many requests, or the quota is used up.
    case limit
    /// Anything else. Only the message says what.
    case other
}

/// A failure as the window gets it.
struct RewriteFailure: Equatable {
    let reason: RewriteFailureReason
    /// What the provider or macOS says, or our own words in English. It can
    /// repeat text of the user, so it never goes into a log.
    let message: String
    /// The id of the provider that was asked.
    var provider: String?

    /// The map that goes over the method channel.
    var arguments: [String: String] {
        var values = ["reason": reason.rawValue, "message": message]
        values["provider"] = provider
        return values
    }

    static let noAccess = RewriteFailure(
        reason: .access, message: "Accessibility permissions missing"
    )
    static let noSelection = RewriteFailure(
        reason: .selection, message: "No text selected or copy failed"
    )
    static let noTargetLanguage = RewriteFailure(
        reason: .language, message: "Choose a target language before rewriting."
    )
    /// Nobody has told us why. Without a message the window says in the
    /// language of the app that the user can try again.
    static let unknown = RewriteFailure(reason: .other, message: "")
}

extension RewriteFailureReason {
    /// The Mac itself has no connection.
    private static let offlineCodes: Set<Int> = [
        NSURLErrorNotConnectedToInternet,
        NSURLErrorDataNotAllowed,
        NSURLErrorInternationalRoamingOff
    ]

    /// Nobody answers at the address.
    private static let unreachableCodes: Set<Int> = [
        NSURLErrorCannotFindHost,
        NSURLErrorCannotConnectToHost,
        NSURLErrorDNSLookupFailed,
        NSURLErrorNetworkConnectionLost
    ]

    /// - Parameter hasFixedAddress: False when the user has typed the address of
    ///   the provider. Then the address may be wrong or the server may be off,
    ///   and the connection is fine.
    init(networkError: Error, hasFixedAddress: Bool) {
        let error = networkError as NSError
        // CFNetwork has its own domain for some failures, such as those of a
        // proxy. Its codes are not the ones that are checked below.
        if error.domain == kCFErrorDomainCFNetwork as String {
            self = .network
            return
        }
        guard error.domain == NSURLErrorDomain else {
            self = .other
            return
        }
        let isOffline = Self.offlineCodes.contains(error.code)
            || hasFixedAddress && Self.unreachableCodes.contains(error.code)
        self = isOffline ? .offline : .network
    }
}
