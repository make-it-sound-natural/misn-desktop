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

    /// Tells what has become of our paste while the app is still behind our
    /// window.
    typealias PasteLook = (String, NSRunningApplication) -> PasteState

    /// Brings the app to the front.
    typealias Activator = (NSRunningApplication) -> Void

    /// Brings our window back when the app that we have brought to the front
    /// is still there.
    typealias Return = (NSRunningApplication) -> Void

    /// Performs the undo-and-paste keystrokes.
    typealias Replacer = (String) -> Void

    private let verifyPaste: PasteVerifier
    private let performReplacementImpl: Replacer?
    private let lookAtPaste: PasteLook
    private let activate: Activator
    private let comeBack: Return
    private let waitForForeground: (NSRunningApplication) -> Void
    private let waitForOptionKey: () -> Void
    private let exchange = PasteExchange()

    /// Counts the replacements. Only the newest one may bring an app to the
    /// front and send keys. Owned by the main queue.
    private var newest = 0

    /// - Parameters:
    ///   - verifyPaste: defaults to the real Accessibility check.
    ///   - performReplacement: defaults to the real keystroke simulation.
    ///   - lookAtPaste: defaults to a short Accessibility check.
    ///   - activate: defaults to the real switch to the other app.
    ///   - comeBack: defaults to the real switch back to our window.
    ///   - waitForForeground: waits for the activated app to receive focus.
    ///   - waitForOptionKey: waits for the user to release Option.
    init(
        verifyPaste: @escaping PasteVerifier = {
            AccessibilityHelper.focusedTextEndsWith($0, for: $1)
        },
        performReplacement: Replacer? = nil,
        lookAtPaste: @escaping PasteLook = {
            AccessibilityHelper.pasteState(
                of: $0, inAppBehind: $1.processIdentifier
            )
        },
        activate: @escaping Activator = {
            $0.activate(options: .activateIgnoringOtherApps)
        },
        comeBack: @escaping Return = {
            guard TextReplacer.isInFront($0) else { return }
            NSApp.activate(ignoringOtherApps: true)
        },
        waitForForeground: @escaping (NSRunningApplication) -> Void = TextReplacer.awaitForeground,
        waitForOptionKey: @escaping () -> Void = TextReplacer.awaitOptionRelease
    ) {
        self.waitForForeground = waitForForeground
        self.waitForOptionKey = waitForOptionKey
        self.verifyPaste = verifyPaste
        self.performReplacementImpl = performReplacement
        self.lookAtPaste = lookAtPaste
        self.activate = activate
        self.comeBack = comeBack
    }

    /// Replaces this app's own previous paste in the app it came from. Call it
    /// on the main queue.
    ///
    /// The undo keystroke is only safe while the text we pasted is still the
    /// last thing before the caret. If the user has typed, deleted, or moved
    /// focus since, the undo would destroy their work, so the replacement is
    /// abandoned instead and the caller falls back to the clipboard. When that
    /// can be seen while the app is still behind our window, it stays there.
    /// Otherwise our window comes back, because it says what has happened.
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

            // The verification makes blocking AX calls into another process,
            // which can stall for as long as that process is busy. Keep it
            // off the main thread — that is the same thread servicing the
            // method channel this call is replying to.
            DispatchQueue.global(qos: .userInitiated).async {
                guard source == .bubble
                    || self.bringToFront(app, with: pasted, number) else {
                    finish(
                        false,
                        "Skipped: \(bundleId) stays behind, our paste has been "
                            + "changed or a new run has begun"
                    )
                    return
                }
                self.waitForOptionKey()
                guard self.verifyPaste(pasted, app) else {
                    if source == .window { self.leave(app, number) }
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
    /// - Returns: false when we have left the app behind: our paste has been
    ///   changed there, or a new run works with what is in front now.
    private func bringToFront(
        _ app: NSRunningApplication,
        with pasted: String,
        _ number: Int
    ) -> Bool {
        guard lookAtPaste(pasted, app) != .changed else { return false }
        let isNewest = DispatchQueue.main.sync {
            if number == newest { activate(app) }
            return number == newest
        }
        guard isNewest else { return false }
        appLog.log("Activating app: \(app.bundleIdentifier ?? "unknown")")
        waitForForeground(app)
        return true
    }

    private static func awaitForeground(_ app: NSRunningApplication) {
        for _ in 0..<50 {
            if DispatchQueue.main.sync(execute: { Self.isInFront(app) }) { break }
            usleep(20_000)
        }
        usleep(100_000)
    }

    /// A new run works with the app in front, so then it stays there.
    private func leave(_ app: NSRunningApplication, _ number: Int) {
        DispatchQueue.main.sync {
            if number == newest { comeBack(app) }
        }
    }

    /// Whether the keys that we send go to this app.
    static func isInFront(_ app: NSRunningApplication) -> Bool {
        let front = NSWorkspace.shared.frontmostApplication
        return front?.processIdentifier == app.processIdentifier
    }

    /// The styles are taken with ⌥1 to ⌥4. While ⌥ is still down, some apps
    /// would read our ⌘Z as ⌥⌘Z.
    private static func awaitOptionRelease() {
        for _ in 0..<25 {
            let flags = CGEventSource.flagsState(.hidSystemState)
            guard flags.contains(.maskAlternate) else { return }
            usleep(20_000)
        }
    }
}
