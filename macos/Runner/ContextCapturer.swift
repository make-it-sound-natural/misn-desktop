import Cocoa
import Carbon

/// Handles capturing text for context storage. The caller has checked that macOS
/// lets this app read and write in other apps.
class ContextCapturer {
    private let appLog = AppLog(category: "ContextCapturer")

    weak var delegate: ContextCapturerDelegate?

    private let checkField: () -> AccessibilityHelper.EditabilityResult
    private let copySelection: ClipboardService.CopySelection

    init(
        checkField: @escaping () -> AccessibilityHelper.EditabilityResult
            = AccessibilityHelper.checkFocusedElementIsEditable,
        copySelection: @escaping ClipboardService.CopySelection
            = ClipboardService.copySelection
    ) {
        self.checkField = checkField
        self.copySelection = copySelection
    }

    func captureAndStoreContext(replace: Bool) {
        appLog.log("captureAndStoreContext triggered (replace: \(replace))")

        let editabilityResult = checkField()
        guard editabilityResult.isEditable else {
            appLog.log(
                "Focused element is not editable: " +
                (editabilityResult.reason ?? "unknown")
            )
            delegate?.contextCapturer(
                self,
                didFailWithNotEditable: editabilityResult.reason ?? "Focus on a text field"
            )
            return
        }

        showProcessingBubble()
        performCapture(replace: replace)
    }

    private func showProcessingBubble() {
        DispatchQueue.main.async {
            let cursorPosition = NSEvent.mouseLocation
            StatusBubble.shared.show(at: cursorPosition, state: .processing)
            StatusBubble.shared.isCopying = true
        }
    }

    private func performCapture(replace: Bool) {
        copySelection { [weak self] capturedText in
            guard let self = self else { return }

            guard let selectedText = capturedText, !selectedText.isEmpty else {
                StatusBubble.shared.hide()
                self.delegate?.contextCapturer(
                    self,
                    didFailWithError: RewriteFailure.noSelection.message
                )
                return
            }

            self.delegate?.contextCapturer(self, didCaptureText: selectedText, replace: replace)
            let texts = self.delegate?.bubbleTexts ?? BubbleTexts()
            StatusBubble.shared.updateState(.success(
                .text(replace ? texts.contextReplaced : texts.contextAppended)
            ))
        }
    }
}

protocol ContextCapturerDelegate: AnyObject {
    func contextCapturer(_ capturer: ContextCapturer, didCaptureText text: String, replace: Bool)
    func contextCapturer(_ capturer: ContextCapturer, didFailWithError error: String)
    func contextCapturer(_ capturer: ContextCapturer, didFailWithNotEditable reason: String)
    /// What the bubble says.
    var bubbleTexts: BubbleTexts { get }
}

extension ContextCapturerDelegate {
    var bubbleTexts: BubbleTexts { BubbleTexts() }
}
