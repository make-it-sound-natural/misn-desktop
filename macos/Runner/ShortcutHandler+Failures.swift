import Foundation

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
        DispatchQueue.main.async {
            self.showEnd(with: failure)
            self.comeForward.start(after: Self.errorPause) {
                self.report(failure)
            }
        }
    }

    /// The text is in the window, but nobody has chosen the language yet.
    func handleMissingLanguage() {
        showEnd(with: .noTargetLanguage)
        askForSetup(.noTargetLanguage)
    }

    func handleCaptureFailure() {
        appLog.log("Error: No text selected or copy failed")
        statusBubble.hide()
        report(.noSelection)
    }

    /// Opens the settings, where the user adds what is missing.
    func askForSetup(_ failure: RewriteFailure) {
        comeForward.start(after: Self.setupPause) {
            self.methodChannelHandler?.sendRewriteFailed(failure)
            self.methodChannelHandler?.sendOpenSettings()
        }
    }

    /// Writes the reason into our window. An older one that still waits for its
    /// time is no news any more.
    func report(_ failure: RewriteFailure) {
        comeForward.cancel()
        guard let bridge = methodChannelHandler else { return }
        bridge.sendRewriteFailed(failure)
        bridge.sendError(failure.message)
        if failure.reason == .auth, let provider = failure.provider {
            bridge.sendProviderAuthFailure(
                provider: provider, message: failure.message
            )
        }
    }

    /// The bubble, and our window if it is open, stop showing a run.
    private func showEnd(with failure: RewriteFailure) {
        methodChannelHandler?.sendRewriteStopped()
        statusBubble.explain(failure.reason)
        statusBubble.updateState(.error(message: failure.message))
    }
}
