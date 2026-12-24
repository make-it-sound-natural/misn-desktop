import Foundation

/// Why a rewrite that the window has started brings no text.
enum RewriteEnd: Error, Equatable {
    case failed(RewriteFailure)
    /// Stopped by the user or replaced by a newer one.
    case cancelled
}

/// One rewrite on its way to the model and back.
///
/// It ends once: with a result or by being cancelled. After that nobody hears
/// of it any more. The main queue and `URLSession` both use it.
final class RewriteTask {
    /// Whether the global shortcut has started it, not the window.
    let isFromShortcut: Bool
    /// The app in which the shortcut was pressed. The result belongs there.
    var appBundleId: String?
    /// Why the model gets no screenshot although the user wants to send one.
    var screenshotWarning: ScreenshotCaptureWarning?
    /// What went wrong. The service sets it before it reports the end.
    var failure: RewriteFailure?

    private let lock = NSLock()
    private let onCancel: () -> Void
    private var request: URLSessionTask?
    private var isOver = false

    /// - Parameter onCancel: Called if the rewrite ends without a result.
    init(isFromShortcut: Bool = false, onCancel: @escaping () -> Void = {}) {
        self.isFromShortcut = isFromShortcut
        self.onCancel = onCancel
    }

    var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return !isOver
    }

    /// Sends a request to the provider. A rewrite may need a second one.
    func send(_ request: URLSessionTask) {
        lock.lock()
        defer { lock.unlock() }
        guard !isOver else {
            request.cancel()
            return
        }
        self.request = request
        request.resume()
    }

    /// Whether the result still counts. True only for the first end.
    @discardableResult
    func finish() -> Bool {
        lock.lock()
        defer {
            isOver = true
            lock.unlock()
        }
        return !isOver
    }

    /// Returns false when the rewrite was over already.
    @discardableResult
    func cancel() -> Bool {
        guard finish() else { return false }
        request?.cancel()
        onCancel()
        return true
    }
}

/// The one rewrite that may run. A new one takes the place of the last, whether
/// the shortcut or the window has started it.
final class RewriteSlot {
    private let lock = NSLock()
    private var current: RewriteTask?

    func start(
        isFromShortcut: Bool = false,
        onCancel: @escaping () -> Void = {}
    ) -> RewriteTask {
        let task = RewriteTask(
            isFromShortcut: isFromShortcut, onCancel: onCancel
        )
        replace(with: task)
        return task
    }

    func cancel() { replace(with: nil) }

    /// Whether a rewrite goes on that the shortcut has started.
    var hasShortcutRun: Bool { shortcutTask?.isRunning ?? false }

    /// Stops the rewrite if the shortcut has started it, and says whether one
    /// was running.
    @discardableResult
    func cancelShortcutRun() -> Bool { shortcutTask?.cancel() ?? false }

    private var shortcutTask: RewriteTask? {
        lock.lock()
        defer { lock.unlock() }
        return current.flatMap { $0.isFromShortcut ? $0 : nil }
    }

    private func replace(with task: RewriteTask?) {
        lock.lock()
        let last = current
        current = task
        lock.unlock()
        last?.cancel()
    }
}
