import Cocoa

/// Handles text replacement in the original application
class TextReplacer {
    /// Where the user has taken the other style.
    enum Source {
        /// In our window. The other app has to come to the front first, and the
        /// text stays on the clipboard.
        case window
        /// In the bubble, with the other app in front. What was on the clipboard
        /// comes back, as after the first paste.
        case bubble
    }

    private let appLog = AppLog(category: "TextReplacer")

    /// Confirms our paste is still at the caret in [app].
    ///
    /// Injectable so the guard around Cmd+Z can be tested without a second
    /// application on screen: a wrong `true` here destroys the user's text.
    typealias PasteVerifier = (String, NSRunningApplication) -> Bool

    /// Performs the undo-and-paste keystrokes.
    typealias Replacer = (String) -> Void

    private let verifyPaste: PasteVerifier
    private let performReplacementImpl: Replacer?
    private let exchange = PasteExchange()

    /// Counts the replacements. Only the newest one may send keys. Owned by the
    /// main queue.
    private var newest = 0

    /// - Parameters:
    ///   - verifyPaste: defaults to the real Accessibility check.
    ///   - performReplacement: defaults to the real keystroke simulation.
    init(
        verifyPaste: @escaping PasteVerifier = {
            AccessibilityHelper.focusedTextEndsWith($0, for: $1)
        },
        performReplacement: Replacer? = nil
    ) {
        self.verifyPaste = verifyPaste
        self.performReplacementImpl = performReplacement
    }

    /// Replaces this app's own previous paste in the app it came from. Call it
    /// on the main queue.
    ///
    /// The undo keystroke is only safe while the text we pasted is still the
    /// last thing before the caret. If the user has typed, deleted, or moved
    /// focus since, the undo would destroy their work, so the replacement is
    /// abandoned instead and the caller falls back to the clipboard.
    /// - Returns: whether the replacement was performed, via [completion].
    func replaceTextInOriginalApp(
        _ text: String,
        lastActiveAppBundleId: String?,
        previouslyPastedText: String?,
        source: Source = .window,
        completion: @escaping (Bool) -> Void
    ) {
        // Every exit reports on the main queue: this completion is wired to a
        // `FlutterResult`, which must be invoked on the platform thread, and
        // the caller records the outcome in state owned by that queue.
        let finish: (Bool, String) -> Void = { [self] replaced, reason in
            appLog.log(reason)
            DispatchQueue.main.async { completion(replaced) }
        }

        appLog.log("replaceTextInOriginalApp triggered")
        guard let bundleId = lastActiveAppBundleId else {
            finish(false, "Skipped: no previous app tracked")
            return
        }
        guard let pasted = previouslyPastedText, !pasted.isEmpty else {
            finish(false, "Skipped: this app has not pasted into \(bundleId)")
            return
        }

        newest += 1
        let number = newest
        DispatchQueue.main.async {
            guard let app = NSRunningApplication.runningApplications(
                withBundleIdentifier: bundleId
            ).first else {
                finish(false, "Skipped: original app is no longer running")
                return
            }

            if source == .window {
                self.appLog.log("Activating app: \(bundleId)")
                app.activate(options: .activateIgnoringOtherApps)
            }

            // The verification makes blocking AX calls into another process,
            // which can stall for as long as that process is busy. Keep it
            // off the main thread — that is the same thread servicing the
            // method channel this call is replying to.
            DispatchQueue.global(qos: .userInitiated).async {
                if source == .window { self.waitUntilInFront(app) }
                self.waitForOptionKey()
                guard self.verifyPaste(pasted, app) else {
                    finish(
                        false,
                        "Skipped: our paste is no longer at the caret in "
                            + bundleId
                    )
                    return
                }

                let isReplaced = self.replace(with: text, in: app, number, source)
                finish(isReplaced, isReplaced
                    ? "Replacement performed"
                    : "Skipped: \(bundleId) is not in front or a new run has begun")
            }
        }
    }

    /// The next run copies text from the app in front. A replacement that has
    /// not sent its keys yet would paste into the middle of it.
    func cancel() { newest += 1 }

    private func replace(
        with text: String,
        in app: NSRunningApplication,
        _ number: Int,
        _ source: Source
    ) -> Bool {
        if let override = performReplacementImpl {
            let isNewest = DispatchQueue.main.sync { number == newest }
            if isNewest { override(text) }
            return isNewest
        }
        return exchange.perform(text, keepsClipboard: source == .bubble) {
            number == newest && Self.isInFront(app)
        }
    }

    /// An app needs a moment until it is in front and has given the focus to
    /// its text field. macOS can also refuse to bring it forward.
    private func waitUntilInFront(_ app: NSRunningApplication) {
        for _ in 0..<50 {
            if DispatchQueue.main.sync(execute: { Self.isInFront(app) }) { break }
            usleep(20_000)
        }
        usleep(100_000)
    }

    /// Whether the keys that we send go to this app.
    static func isInFront(_ app: NSRunningApplication) -> Bool {
        let front = NSWorkspace.shared.frontmostApplication
        return front?.processIdentifier == app.processIdentifier
    }

    /// The styles are taken with ⌥1 to ⌥4. While ⌥ is still down, some apps
    /// would read our ⌘Z as ⌥⌘Z.
    private func waitForOptionKey() {
        for _ in 0..<25 {
            let flags = CGEventSource.flagsState(.hidSystemState)
            guard flags.contains(.maskAlternate) else { return }
            usleep(20_000)
        }
    }
}
