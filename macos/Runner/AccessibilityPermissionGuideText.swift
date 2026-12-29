import Foundation

/// The words of the guide for Accessibility, in the language of the app.
struct AccessibilityPermissionGuideText {
    /// Nobody sees it, but VoiceOver says it.
    let title: String
    let instruction: String
    /// For a list that shows the app as turned on, saved for another build.
    let oldEntry: String
    let stillMissing: String
    let checkAgain: String
    /// Said to VoiceOver when the guide goes because the permission is there.
    let granted: String

    init(arguments: Any?) {
        let data = arguments as? [String: String] ?? [:]
        title = data["title"] ?? "Accessibility"
        instruction = data["instruction"]
            ?? "Drag this app into the Accessibility list, then turn it on."
        oldEntry = data["oldEntry"] ?? """
        Already in the list and turned on? Select it, remove it with the − \
        button, then drag it in again.
        """
        stillMissing = data["stillMissing"] ?? "This app doesn't have access yet."
        checkAgain = data["checkAgain"] ?? "Check Again"
        granted = data["granted"] ?? "Accessibility is granted."
    }
}
