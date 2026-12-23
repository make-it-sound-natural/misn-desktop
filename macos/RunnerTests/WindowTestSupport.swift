import Cocoa

/// A window that never comes to the screen, says about itself what a test needs,
/// and notes what it is asked to do.
final class SpyWindow: NSWindow {
    var isShown = false
    var fillsScreen = false
    private(set) var asked: [String] = []

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: true
        )
        isReleasedWhenClosed = false
    }

    override var isVisible: Bool { isShown }

    override var styleMask: NSWindow.StyleMask {
        get { fillsScreen ? super.styleMask.union(.fullScreen) : super.styleMask }
        set { super.styleMask = newValue }
    }

    override func performDrag(with event: NSEvent) { asked.append("drag") }
    override func performZoom(_ sender: Any?) { asked.append("zoom") }
    override func performMiniaturize(_ sender: Any?) { asked.append("minimize") }
}

/// The settings of macOS for a double click on a title bar, whatever this Mac
/// has.
final class DoubleClickSettings: UserDefaults {
    var action: String? = "Maximize"
    var minimizes = false

    override func string(forKey key: String) -> String? {
        key == "AppleActionOnDoubleClick" ? action : nil
    }

    override func bool(forKey key: String) -> Bool {
        key == "AppleMiniaturizeOnDoubleClick" && minimizes
    }
}
