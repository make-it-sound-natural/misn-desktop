import Cocoa

/// The window of a guide beside System Settings. It comes and goes like the
/// main one.
final class GuidePanel: NSPanel {
    private lazy var fader = WindowFader(window: self)

    /// What Escape does, for a guide without a button that has it.
    var onEscape: (() -> Void)?

    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection {
        .leftToRight
    }

    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        fader.order(place) { super.order(place, relativeTo: otherWin) }
    }

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == "\u{1b}", let onEscape {
            onEscape()
        } else {
            super.keyDown(with: event)
        }
    }
}
