import Foundation

struct ScreenRecordingPermissionGuidePresentation {
    let manualAddRequired: Bool

    var showsDragInstructions: Bool {
        manualAddRequired
    }

    var showsRevealInFinder: Bool {
        manualAddRequired
    }
}

struct ScreenRecordingPermissionGuideText {
    let title: String
    let message: String
    let dragInstruction: String
    let openSettings: String
    let revealInFinder: String
    let checkAgain: String
    let cancel: String
    let stillMissing: String
    let debugHint: String
    let manualAddRequired: Bool
    let openSettingsOnAppear: Bool

    var presentation: ScreenRecordingPermissionGuidePresentation {
        ScreenRecordingPermissionGuidePresentation(
            manualAddRequired: manualAddRequired
        )
    }

    init(arguments: Any?) {
        let data = arguments as? [String: Any] ?? [:]
        title = data["title"] as? String ?? """
        Screen Recording permission required
        """
        message = data["message"] as? String ?? """
        Add this app to Screen Recording, then enable it.
        """
        dragInstruction = data["dragInstruction"] as? String ?? """
        Drag this app into the Screen Recording list, then enable it.
        """
        openSettings = data["openSettings"] as? String ?? "Open System Settings"
        revealInFinder = data["revealInFinder"] as? String ?? "Reveal in Finder"
        checkAgain = data["checkAgain"] as? String ?? "Check Again"
        cancel = data["cancel"] as? String ?? "Cancel"
        stillMissing = data["stillMissing"] as? String ?? """
        Screen Recording is still not granted.
        """
        debugHint = data["debugHint"] as? String ?? """
        If macOS asked for Terminal or iTerm, grant that launcher or open the \
        built .app directly.
        """
        manualAddRequired = data["manualAddRequired"] as? Bool ?? true
        openSettingsOnAppear = data["openSettingsOnAppear"] as? Bool ?? false
    }
}
