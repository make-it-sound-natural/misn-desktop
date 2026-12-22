import Foundation

/// The words of the bubble in the language of the app. Dart sends them from its
/// ARB files; until then they are English.
struct BubbleTexts: Equatable {
    var styles: [StyleTone: String] = [:]
    var contextReplaced = "Context replaced"
    var contextAppended = "Context appended"
    var copied = "Copied to clipboard"

    init() {
        for tone in StyleTone.allCases { styles[tone] = tone.rawValue }
    }

    /// - Parameter values: The arguments of `setBubbleTexts`. What is missing
    ///   stays English.
    init(_ values: [String: Any]) {
        self.init()
        let names = values["styles"] as? [String: String] ?? [:]
        for (key, name) in names {
            if let tone = StyleTone(rawValue: key) { styles[tone] = name }
        }
        contextReplaced = values["contextReplaced"] as? String ?? contextReplaced
        contextAppended = values["contextAppended"] as? String ?? contextAppended
        copied = values["copied"] as? String ?? copied
    }
}
