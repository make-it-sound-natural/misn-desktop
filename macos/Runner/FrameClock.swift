import Foundation
import QuartzCore

/// Calls `step` on every frame until it returns false. Nothing runs while the
/// picture stands still.
final class FrameClock {
    /// Gets the seconds since the frame before.
    var step: (Double) -> Bool = { _ in false }

    private var timer: Timer?
    private var last = 0.0
    private static let longestStep = 0.05

    var isRunning: Bool { timer != nil }

    deinit { timer?.invalidate() }

    /// Moves until `step` returns false. Without a movement `step` goes to the
    /// end at once: it gets endless seconds.
    func run(animated: Bool = !ReduceMotionObserver.isReduced) {
        if animated {
            start()
        } else {
            stop()
            _ = step(.infinity)
        }
    }

    func start() {
        guard timer == nil else { return }
        last = CACurrentMediaTime()
        let timer = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in
            self?.tick()
        }
        // `.common`: goes on while a menu is open or a window is dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let now = CACurrentMediaTime()
        // After a pause the movement goes on, it does not catch up.
        let seconds = min(now - last, Self.longestStep)
        last = now
        if !step(seconds) { stop() }
    }
}
