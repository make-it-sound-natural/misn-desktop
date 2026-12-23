import Foundation

/// One call that waits for its time. A new one takes its place.
///
/// Lives on the main queue.
final class DelayedCall {
    typealias Wait = (TimeInterval, @escaping () -> Void) -> Void

    private let wait: Wait
    /// Counts the calls, so that one that was dropped is recognised.
    private var number = 0

    init(wait: @escaping Wait = DelayedCall.waitOnMain) {
        self.wait = wait
    }

    static func waitOnMain(_ delay: TimeInterval, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: action)
    }

    func start(after delay: TimeInterval, _ action: @escaping () -> Void) {
        number += 1
        let number = number
        wait(delay) { [weak self] in
            guard number == self?.number else { return }
            action()
        }
    }

    func cancel() { number += 1 }
}
