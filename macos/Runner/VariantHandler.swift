import Cocoa
import Carbon

/// Handles processing results and pasting variants
class VariantHandler {
    struct ProcessingContext {
        let fullContent: String?
        let correctedText: String?
        let lastActiveAppBundleId: String?
        let simulateKeyPress: (CGKeyCode, CGEventFlags) -> Void
        let log: (String) -> Void
    }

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
    private let restoreDelay: (ClipboardSnapshot) -> TimeInterval

    weak var delegate: VariantHandlerDelegate?

    init(
        pasteboard: NSPasteboard = .general,
        statusBubble: StatusBubbleControlling = StatusBubble.shared,
        frontmostBundleId: @escaping () -> String? = {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        },
        pasteDelayMicroseconds: useconds_t = 50_000,
        restoreDelay: @escaping (ClipboardSnapshot) -> TimeInterval =
            VariantHandler.defaultRestoreDelay
    ) {
        self.pasteboard = pasteboard
        self.statusBubble = statusBubble
        self.frontmostBundleId = frontmostBundleId
        self.pasteDelayMicroseconds = pasteDelayMicroseconds
        self.restoreDelay = restoreDelay
    }

    /// Returns whether the text was pasted into the other app.
    @discardableResult
    func handleProcessingResult(_ context: ProcessingContext) -> Bool {
        let fullContent = context.fullContent
        let correctedText = context.correctedText
        let log = context.log
        guard let correctedText = correctedText, let fullContent = fullContent else {
            handleFailure(log: log)
            return false
        }

        log("OpenAI response received. Variants generated.")
        delegate?.variantHandler(self, didGenerateVariants: fullContent)

        if checkWindowChanged(context.lastActiveAppBundleId, log: log) {
            handleWindowChanged()
            return false
        }

        pasteAndRestore(
            correctedText,
            bundleId: context.lastActiveAppBundleId,
            simulateKeyPress: context.simulateKeyPress,
            log: log
        )
        return true
    }

    private func handleFailure(log: @escaping (String) -> Void) {
        log("Error: Failed to get correction (callback returned nil)")
        DispatchQueue.main.async {
            if !self.statusBubble.isShowingError {
                log("Hiding bubble (not showing error)")
                self.statusBubble.hide()
            } else {
                log("Bubble showing error - not hiding")
            }
        }
        delegate?.variantHandler(self, didFailWithError: "Failed to get correction")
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

    private func pasteAndRestore(
        _ text: String,
        bundleId: String?,
        simulateKeyPress: @escaping (CGKeyCode, CGEventFlags) -> Void,
        log: @escaping (String) -> Void
    ) {
        log("Preparing to paste corrected text...")
        let prepared = ClipboardService.snapshotAndSetTransientContent(
            text,
            pasteboard: pasteboard
        )

        usleep(pasteDelayMicroseconds)

        log("Simulating Cmd+V")
        simulateKeyPress(CommandKey.code(for: "v"), .maskCommand)

        DispatchQueue.main.async {
            self.statusBubble.updateState(.success)
        }

        let delay = restoreDelay(prepared.snapshot)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            let restored = ClipboardService.restore(
                prepared.snapshot,
                expectedChangeCount: prepared.changeCount,
                pasteboard: self.pasteboard
            )
            if restored {
                log("Restored original clipboard content")
            } else {
                log("Skipped clipboard restore (pasteboard changed)")
            }
        }

        delegate?.variantHandler(
            self,
            didCompleteSuccessfully: true,
            pastedText: text,
            inApp: bundleId
        )
    }
}

protocol VariantHandlerDelegate: AnyObject {
    func variantHandler(_ handler: VariantHandler, didGenerateVariants content: String)
    func variantHandler(_ handler: VariantHandler, didFailWithError error: String)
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
