import Cocoa

/// The window of a guide beside System Settings. It comes and goes like the
/// main one.
final class GuidePanel: NSPanel {
    private lazy var fader = WindowFader(window: self)

    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection {
        .leftToRight
    }

    /// Escape closes it.
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        fader.order(place) { super.order(place, relativeTo: otherWin) }
    }
}
