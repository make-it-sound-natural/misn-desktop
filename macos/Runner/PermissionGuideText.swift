import Foundation

/// The words of the guide for a permission, in the language of the app.
struct PermissionGuideText {
    let title: String
    /// The first step: what to drag, and where to.
    let drag: String
    /// The second step.
    let turnOn: String
    /// What macOS may ask after the second step. Only Screen Recording has it.
    let reopen: String?
    /// For a list that shows the app as turned on, saved for another build.
    let oldEntryTitle: String
    let oldEntry: String
    let stillMissing: String
    let checkAgain: String
    let close: String
    /// Said to VoiceOver when the guide goes because the permission is there.
    let granted: String

    init(permission: GuidedPermission, arguments: Any?) {
        let data = arguments as? [String: String] ?? [:]
        let isRecording = permission == .screenRecording
        title = data["title"]
            ?? (isRecording ? "Allow Screen Recording" : "Allow Accessibility")
        drag = data["drag"]
            ?? (isRecording ? "Drag this app into the top list." : "Drag this app into the list.")
        turnOn = data["turnOn"] ?? "Turn it on. This window will close."
        reopen = isRecording
            ? data["reopen"] ?? """
            macOS may ask to quit and reopen the app. That's fine: your choice \
            is kept.
            """
            : nil
        oldEntryTitle = data["oldEntryTitle"] ?? "Already in the list and turned on?"
        oldEntry = data["oldEntry"] ?? """
        That's an older copy. Select it, click\u{a0}−, then drag this app in \
        again.
        """
        stillMissing = data["stillMissing"] ?? "This app doesn't have access yet."
        checkAgain = data["checkAgain"] ?? "Check Again"
        close = data["close"] ?? "Close"
        granted = data["granted"]
            ?? (isRecording ? "Screen Recording is granted." : "Accessibility is granted.")
    }
}
