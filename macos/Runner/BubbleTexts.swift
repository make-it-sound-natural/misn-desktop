import Foundation

/// The words of the bubble in the language of the app. Dart sends them from its
/// ARB files; until then they are English.
struct BubbleTexts: Equatable {
    var styles: [StyleTone: String] = [:]
    var contextReplaced = "Context replaced"
    var contextAppended = "Context appended"
    /// The other app did not take another style.
    var copied = "Not replaced, text copied"

    // Only VoiceOver says the others, the bubble has a sign for them.
    var rewriting = "Rewriting"
    var copying = "Copying"
    var done = "Done"
    var windowChanged = "Window changed"
    var setup = "Set up a provider"
    var language = "Choose a target language"
    var auth = "Key rejected"
    var offline = "No connection"
    var notEditable = "Cursor is not in an editable field"
    var misnSignIn = "Sign in to MISN"
    var misnQuota = "Quota used up"
    var misnInput = "Enter text"
    var misnLength = "Text too long"
    var misnRate = "Try again later"
    var misnModel = "No variants"
    var misnUnavailable = "MISN unavailable"
    var misnTerms = "Read the notice in the app first"
    var misnGuest = "Guest access unavailable"
    var misnKeychain = "Keychain unavailable"
    var error = "Error"

    init() {
        for tone in StyleTone.allCases { styles[tone] = tone.rawValue }
    }

    /// - Parameter values: The arguments of `setBubbleTexts`, by the names
    ///   above and by the names that the styles are saved with. What is missing
    ///   stays English.
    init(_ values: [String: Any]) {
        self.init()
        for tone in StyleTone.allCases {
            if let name = values[tone.rawValue] as? String { styles[tone] = name }
        }
        func read(_ key: String, _ path: WritableKeyPath<BubbleTexts, String>) {
            if let text = values[key] as? String { self[keyPath: path] = text }
        }
        read("contextReplaced", \.contextReplaced)
        read("contextAppended", \.contextAppended)
        read("copied", \.copied)
        read("rewriting", \.rewriting)
        read("copying", \.copying)
        read("done", \.done)
        read("windowChanged", \.windowChanged)
        read("setup", \.setup)
        read("language", \.language)
        read("auth", \.auth)
        read("offline", \.offline)
        read("notEditable", \.notEditable)
        read("misnSignIn", \.misnSignIn)
        read("misnQuota", \.misnQuota)
        read("misnInput", \.misnInput)
        read("misnLength", \.misnLength)
        read("misnRate", \.misnRate)
        read("misnModel", \.misnModel)
        read("misnUnavailable", \.misnUnavailable)
        read("misnTerms", \.misnTerms)
        read("misnGuest", \.misnGuest)
        read("misnKeychain", \.misnKeychain)
        read("error", \.error)
    }

    /// The word for a failed run. The window tells the whole reason.
    func word(for reason: RewriteFailureReason) -> String {
        switch reason {
        case .misnSignIn, .misnQuota, .misnInput, .misnLength, .misnRate, .misnModel, .misnUnavailable,
             .misnTerms, .misnGuest, .misnKeychain:
            return accountWord(for: reason)
        case .setup: return setup
        case .language: return language
        case .auth: return auth
        case .offline: return offline
        case .notEditable: return notEditable
        case .access, .selection, .network, .limit, .other: return error
        }
    }

    private func accountWord(for reason: RewriteFailureReason) -> String {
        let words: [RewriteFailureReason: String] = [
            .misnSignIn: misnSignIn, .misnQuota: misnQuota,
            .misnInput: misnInput, .misnLength: misnLength,
            .misnRate: misnRate, .misnModel: misnModel,
            .misnUnavailable: misnUnavailable, .misnTerms: misnTerms,
            .misnGuest: misnGuest, .misnKeychain: misnKeychain
        ]
        return words[reason] ?? error
    }
}
