import Foundation

/// Why a rewrite that the window has started brings no text.
enum RewriteFailure: Error, Equatable {
    case failed(String)
    /// Stopped by the user or replaced by a newer one.
    case cancelled
}

/// One rewrite on its way to the model and back.
///
/// It ends once: with a result or by being cancelled. After that nobody hears
/// of it any more. The main queue and `URLSession` both use it.
final class RewriteTask {
    private let lock = NSLock()
    private let onCancel: () -> Void
    private var request: URLSessionTask?
    private var isOver = false

    /// - Parameter onCancel: Called if the rewrite ends without a result.
    init(onCancel: @escaping () -> Void = {}) {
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
    func finish() -> Bool {
        lock.lock()
        defer {
            isOver = true
            lock.unlock()
        }
        return !isOver
    }

    func cancel() {
        guard finish() else { return }
        request?.cancel()
        onCancel()
    }
}

/// The one rewrite that may run. A new one takes the place of the last, whether
/// the shortcut or the window has started it.
final class RewriteSlot {
    private let lock = NSLock()
    private var current: RewriteTask?

    func start(onCancel: @escaping () -> Void = {}) -> RewriteTask {
        let task = RewriteTask(onCancel: onCancel)
        replace(with: task)
        return task
    }

    func cancel() { replace(with: nil) }

    private func replace(with task: RewriteTask?) {
        lock.lock()
        let last = current
        current = task
        lock.unlock()
        last?.cancel()
    }
}
