import Cocoa

/// Lets a window come and go softly, and at once when macOS asks for less
/// motion.
///
/// A window calls it in `order(_:relativeTo:)`, where every way to show or to
/// hide it ends.
final class WindowFader {
    static let duration: TimeInterval = 0.16

    private weak var window: NSWindow?
    private let isCalm: () -> Bool
    private var isHeld = false

    init(
        window: NSWindow,
        isCalm: @escaping () -> Bool = {
            NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }
    ) {
        self.window = window
        self.isCalm = isCalm
    }

    /// Keeps the window invisible until `release()`, but not longer than `limit`.
    func hold(atMost limit: TimeInterval) {
        isHeld = true
        window?.alphaValue = 0
        DispatchQueue.main.asyncAfter(deadline: .now() + limit) { [weak self] in
            self?.release()
        }
    }

    func release() {
        guard isHeld else { return }
        isHeld = false
        fadeIn()
    }

    func order(_ place: NSWindow.OrderingMode, _ change: () -> Void) {
        guard let window else { return change() }
        let appears = place != .out && !window.isVisible && !window.isMiniaturized
        window.animationBehavior = place == .out && !isCalm() ? Self.leaving : .none
        if appears { window.alphaValue = 0 }
        change()
        if appears && !isHeld { fadeIn() }
    }

    /// AppKit fades the window out by itself, while it is gone already for the
    /// app. The windows of macOS 26 shrink a little at the same time.
    private static var leaving: NSWindow.AnimationBehavior {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *) { return .documentWindow }
        #endif
        return .utilityWindow
    }

    private func fadeIn() {
        guard let window else { return }
        guard !isCalm() else {
            window.alphaValue = 1
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            window.animator().alphaValue = 1
        }
    }
}
