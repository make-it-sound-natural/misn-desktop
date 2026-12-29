import Foundation

/// The words of the guide for a permission, in the language of the app.
struct PermissionGuideText {
    private static let appLog = AppLog(category: "PermissionGuide")

    /// The name of the window, which has no title to see.
    let title: String
    /// What to drag, and where to.
    let drag: String
    /// What is left to do once the app is in the list.
    let turnOn: String
    /// The link for a list that shows the app as turned on, though macOS
    /// refuses it: the entry is saved for another build.
    let link: String
    /// What to do then.
    let oldEntryTitle: String
    let oldEntry: String
    /// Says that the permission is there.
    let granted: String

    /// Dart sends every word. One that is missing stays empty, and the log
    /// names it.
    init(arguments: Any?) {
        let data = arguments as? [String: String] ?? [:]
        func words(_ key: String) -> String {
            if let words = data[key] { return words }
            Self.appLog.log("The permission guide has no words for \(key)")
            return ""
        }
        title = words("title")
        drag = words("drag")
        turnOn = words("turnOn")
        link = words("link")
        oldEntryTitle = words("oldEntryTitle")
        oldEntry = words("oldEntry")
        granted = words("granted")
    }
}
