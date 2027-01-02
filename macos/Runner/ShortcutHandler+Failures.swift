import Cocoa

/// What the user hears when a shortcut brings no text. The bubble says it at
/// once beside the pointer. Then our window comes to the front with the reason:
/// Dart brings it forward when it hears of a failure.
extension ShortcutHandler {
    /// How long the bubble is seen before our window covers the other app.
    private static let errorPause: TimeInterval = 0.5
    /// A little longer: the settings do not say why they open.
    private static let setupPause: TimeInterval = 0.7

    /// The provider or the network has failed after the text was copied.
    func handleRewriteFailure(_ failure: RewriteFailure) {
        appLog.log("LLM request failed")
        appLog.debugOnly("LLM request failed: \(failure.message)")
        endRun(with: failure)
    }

    /// The text is in the window, but it was not rewritten.
    func endRun(with failure: RewriteFailure) {
        let run = runIdentifier
        DispatchQueue.main.async {
            guard self.runIdentifier == run else { return }
            self.showEnd(with: failure)
            self.comeForward.start(after: Self.errorPause) {
                guard self.runIdentifier == run else { return }
                self.report(failure, ofRun: true)
            }
        }
    }

    /// The cursor is in no field that takes text. Our window stays where it is,
    /// so only the bubble shows that the shortcut was heard. While it turns
    /// for a run or a copy, that goes on, and so does the bubble.
    func handleNotEditable(_ reason: String) {
        if !statusBubble.isRunning {
            statusBubble.show(
                at: NSEvent.mouseLocation, state: .error(.notEditable)
            )
        }
        methodChannelHandler?.sendNotEditable(reason)
    }

    /// - Parameter hasStoppedRun: Whether the shortcut has ended an earlier
    ///   run. Our window still shows that one and waits for the new text.
    func handleCaptureFailure(hasStoppedRun: Bool = false) {
        appLog.log("Error: No text selected or copy failed")
        statusBubble.hide()
        if hasStoppedRun { methodChannelHandler?.sendRewriteStopped() }
        report(.noSelection, ofRun: true)
    }

    /// The window opens the settings, where the user adds what is missing.
    func askForSetup(_ failure: RewriteFailure) {
        log(failure)
        comeForward.start(after: Self.setupPause) {
            self.methodChannelHandler?.sendRewriteFailed(failure, ofRun: false)
        }
    }

    /// Writes the reason into our window. An older one that still waits for its
    /// time is no news any more.
    ///
    /// - Parameter ofRun: Whether the current run has failed. Otherwise nothing
    ///   was started, and a run that our window shows goes on.
    func report(_ failure: RewriteFailure, ofRun: Bool = false) {
        log(failure)
        comeForward.cancel()
        methodChannelHandler?.sendRewriteFailed(failure, ofRun: ofRun)
    }

    /// Only the reason: the message can repeat text of the user.
    private func log(_ failure: RewriteFailure) {
        appLog.log("Shortcut failed: \(failure.reason.rawValue)")
    }

    /// The bubble, and our window if it is open, stop showing a run.
    private func showEnd(with failure: RewriteFailure) {
        methodChannelHandler?.sendRewriteStopped()
        statusBubble.updateState(.error(failure.reason))
    }
}
