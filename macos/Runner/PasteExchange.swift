import Cocoa

/// Takes back our own paste and puts another text in its place, with ⌘Z and ⌘V.
///
/// The keys go to whatever app is in front, so the caller decides at the very
/// last moment whether they may be sent.
final class PasteExchange {
    private let appLog = AppLog(category: "PasteExchange")
    private let pasteboard: NSPasteboard
    private let press: (Character) -> Void
    private let restoreDelay: (ClipboardSnapshot) -> TimeInterval

    /// - Parameters:
    ///   - press: Presses a letter together with ⌘. The default is the real
    ///     one.
    ///   - restoreDelay: How long the other app may take to read the clipboard.
    init(
        pasteboard: NSPasteboard = .general,
        press: @escaping (Character) -> Void = CommandKey.press,
        restoreDelay: @escaping (ClipboardSnapshot) -> TimeInterval =
            VariantHandler.defaultRestoreDelay
    ) {
        self.pasteboard = pasteboard
        self.press = press
        self.restoreDelay = restoreDelay
    }

    /// Not on the main queue: it waits between both keys.
    /// - Parameters:
    ///   - keepsClipboard: Puts back what was on the clipboard, as a first
    ///     paste does. Otherwise the text stays there.
    ///   - isAllowed: Asked on the main queue directly before the first key.
    ///     There a new run begins too, so none can come between.
    /// - Returns: Whether the keys were sent.
    func perform(
        _ text: String,
        keepsClipboard: Bool,
        isAllowed: () -> Bool
    ) -> Bool {
        var last: (snapshot: ClipboardSnapshot, changeCount: Int)?
        let isStarted = DispatchQueue.main.sync { () -> Bool in
            guard isAllowed() else { return false }
            if keepsClipboard {
                last = ClipboardService.snapshotAndSetTransientContent(
                    text, pasteboard: pasteboard
                )
            } else {
                ClipboardService.setContent(text, pasteboard: pasteboard)
            }
            appLog.log("Clipboard updated with new text")
            appLog.log("Simulating Cmd+Z (Undo)")
            press("z")
            return true
        }
        guard isStarted else { return false }

        usleep(50_000)
        appLog.log("Simulating Cmd+V (Paste)")
        press("v")
        if let last { restore(last.snapshot, last.changeCount) }
        return true
    }

    private func restore(_ snapshot: ClipboardSnapshot, _ changeCount: Int) {
        let pasteboard = pasteboard
        DispatchQueue.main.asyncAfter(deadline: .now() + restoreDelay(snapshot)) {
            ClipboardService.restore(
                snapshot, expectedChangeCount: changeCount, pasteboard: pasteboard
            )
        }
    }
}
