import Cocoa
import Carbon

/// Handles processing results and pasting variants. Lives on the main queue.
class VariantHandler {
    struct ProcessingContext {
        let fullContent: String
        let correctedText: String
        /// What the bubble shows beside the check mark after the paste.
        let words: BubbleWords
        let lastActiveAppBundleId: String?
        let simulateKeyPress: (CGKeyCode, CGEventFlags) -> Void
        let log: (String) -> Void
        /// Whether the result still is that of the newest run. Asked once more
        /// right before the paste.
        var isCurrent: () -> Bool = { true }
        /// Runs once the text was pasted into the other app.
        var onPasted: () -> Void = {}
    }

    /// Our text on the clipboard, and what was there before.
    private typealias Prepared = (snapshot: ClipboardSnapshot, changeCount: Int)

    static let textRestoreDelaySeconds: TimeInterval = 0.6
    static let nonTextRestoreDelaySeconds: TimeInterval = 1.2

    static func defaultRestoreDelay(
        for snapshot: ClipboardSnapshot
    ) -> TimeInterval {
        snapshot.containsNonText
            ? nonTextRestoreDelaySeconds
            : textRestoreDelaySeconds
    }

    private let pasteboard: NSPasteboard
    private let statusBubble: StatusBubbleControlling
    private let frontmostBundleId: () -> String?
    private let pasteDelayMicroseconds: useconds_t
    private let wait: DelayedCall.Wait
    private let restoreDelay: (ClipboardSnapshot) -> TimeInterval

    weak var delegate: VariantHandlerDelegate?

    init(
        pasteboard: NSPasteboard = .general,
        statusBubble: StatusBubbleControlling = StatusBubble.shared,
        frontmostBundleId: @escaping () -> String? = {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        },
        pasteDelayMicroseconds: useconds_t = 50_000,
        wait: @escaping DelayedCall.Wait = DelayedCall.waitOnMain,
        restoreDelay: @escaping (ClipboardSnapshot) -> TimeInterval =
            VariantHandler.defaultRestoreDelay
    ) {
        self.pasteboard = pasteboard
        self.statusBubble = statusBubble
        self.frontmostBundleId = frontmostBundleId
        self.pasteDelayMicroseconds = pasteDelayMicroseconds
        self.wait = wait
        self.restoreDelay = restoreDelay
    }

    /// Tells of the variants and pastes the corrected text, unless the user has
    /// gone to another app.
    func handleProcessingResult(_ context: ProcessingContext) {
        let log = context.log
        log("OpenAI response received. Variants generated.")
        delegate?.variantHandler(self, didGenerateVariants: context.fullContent)

        if checkWindowChanged(context.lastActiveAppBundleId, log: log) {
            handleWindowChanged()
            return
        }

        log("Preparing to paste corrected text...")
        let prepared = ClipboardService.snapshotAndSetTransientContent(
            context.correctedText,
            pasteboard: pasteboard
        )
        afterPasteDelay { self.paste(context, prepared: prepared) }
    }

    /// The other app may need a moment until it sees the new clipboard. Our
    /// window goes on working meanwhile.
    private func afterPasteDelay(_ action: @escaping () -> Void) {
        guard pasteDelayMicroseconds > 0 else { return action() }
        wait(TimeInterval(pasteDelayMicroseconds) / 1_000_000, action)
    }

    /// Since the text was put on the clipboard, a new run, a new copy or a
    /// change of the app may have made the paste wrong.
    private func paste(_ context: ProcessingContext, prepared: Prepared) {
        guard context.isCurrent() else {
            restore(prepared, log: context.log)
            return
        }
        let isOurs = pasteboard.changeCount == prepared.changeCount
            && !ClipboardService.isCopying(from: pasteboard)
        guard isOurs, !checkWindowChanged(context.lastActiveAppBundleId, log: context.log) else {
            restore(prepared, log: context.log)
            handleWindowChanged()
            return
        }
        pasteAndRestore(context, prepared: prepared)
    }

    private func checkWindowChanged(_ lastActiveAppBundleId: String?, log: @escaping (String) -> Void) -> Bool {
        let currentBundleId = frontmostBundleId()
        let changed = currentBundleId != lastActiveAppBundleId

        if changed {
            log("Window changed during processing - skipping auto-paste")
            log("Original: \(lastActiveAppBundleId ?? "nil"), Current: \(currentBundleId ?? "nil")")
        }

        return changed
    }

    private func handleWindowChanged() {
        DispatchQueue.main.async {
            self.statusBubble.updateState(.cancelled)
        }

        delegate?.variantHandler(self, didChangeWindow: true)
    }

    private func pasteAndRestore(_ context: ProcessingContext, prepared: Prepared) {
        context.log("Simulating Cmd+V")
        context.simulateKeyPress(CommandKey.code(for: "v"), .maskCommand)

        DispatchQueue.main.async {
            self.statusBubble.updateState(.success(context.words))
        }

        let delay = restoreDelay(prepared.snapshot)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            self.restore(prepared, log: context.log)
        }

        delegate?.variantHandler(
            self,
            didCompleteSuccessfully: true,
            pastedText: context.correctedText,
            inApp: context.lastActiveAppBundleId
        )
        context.onPasted()
    }

    private func restore(_ prepared: Prepared, log: (String) -> Void) {
        let restored = ClipboardService.restore(
            prepared.snapshot,
            expectedChangeCount: prepared.changeCount,
            pasteboard: pasteboard
        )
        if restored {
            log("Restored original clipboard content")
        } else {
            log("Skipped clipboard restore (pasteboard changed)")
        }
    }
}

protocol VariantHandlerDelegate: AnyObject {
    func variantHandler(_ handler: VariantHandler, didGenerateVariants content: String)
    func variantHandler(_ handler: VariantHandler, didChangeWindow: Bool)
    /// - Parameters:
    ///   - pastedText: the exact text written into [bundleId]. Carried here so
    ///     the delegate records what *this* run pasted, rather than pairing a
    ///     stored variant with whatever app happens to be frontmost by the
    ///     time the callback lands.
    func variantHandler(
        _ handler: VariantHandler,
        didCompleteSuccessfully: Bool,
        pastedText: String?,
        inApp bundleId: String?
    )
}
