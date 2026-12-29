import Foundation

/// The words of the guide for a permission, in the language of the app.
struct PermissionGuideText {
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

    init(permission: GuidedPermission, arguments: Any?) {
        let data = arguments as? [String: String] ?? [:]
        let isRecording = permission == .screenRecording
        title = data["title"]
            ?? (isRecording ? "Allow Screen Recording" : "Allow Accessibility")
        drag = data["drag"]
            ?? (isRecording ? "Drag this into the top list" : "Drag this into the list")
        turnOn = data["turnOn"] ?? "Now turn it on"
        link = data["link"] ?? "Already turned on?"
        oldEntryTitle = data["oldEntryTitle"] ?? "Remove the old copy first"
        oldEntry = data["oldEntry"] ?? """
        Select it, click\u{a0}− below the list, then drag this in again.
        """
        granted = data["granted"]
            ?? (isRecording ? "Screen Recording is granted." : "Accessibility is granted.")
    }
}
