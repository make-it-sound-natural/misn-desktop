import Cocoa

/// Moves the window where the page has nothing to click, and answers a double
/// click there as macOS does on a title bar.
final class WindowDragger {
    private weak var window: NSWindow?
    private let isButtonDown: () -> Bool
    private let defaults: UserDefaults
    private let endPress: (NSEvent) -> Void

    private var press: NSEvent?
    private var clicks = 0

    /// `endPress` tells the page that the button is up again.
    init(
        window: NSWindow,
        isButtonDown: @escaping () -> Bool = { NSEvent.pressedMouseButtons & 1 == 1 },
        defaults: UserDefaults = .standard,
        endPress: @escaping (NSEvent) -> Void
    ) {
        self.window = window
        self.isButtonDown = isButtonDown
        self.defaults = defaults
        self.endPress = endPress
    }

    /// Takes every press of the left button in the window. The page answers a
    /// little later, and macOS moves a window only with the event of the press.
    func remember(_ press: NSEvent) {
        self.press = press
        if press.clickCount == 1 { clicks = 0 }
    }

    /// The pointer moves after a press on an empty part of the page.
    func drag() {
        guard let window, let press, isButtonDown() else { return }
        window.performDrag(with: press)
        // macOS follows the pointer from here on and can keep the release for
        // itself. The page would wait for it and miss the next click.
        let release = NSEvent.mouseEvent(
            with: .leftMouseUp,
            location: press.locationInWindow,
            modifierFlags: press.modifierFlags,
            timestamp: ProcessInfo.processInfo.systemUptime,
            windowNumber: press.windowNumber,
            context: nil,
            eventNumber: press.eventNumber,
            clickCount: press.clickCount,
            pressure: 0
        )
        if let release { endPress(release) }
    }

    /// An empty part of the page was clicked. A double click counts only if both
    /// clicks came here: the first one can have hit a button that is gone since.
    func click() {
        clicks += 1
        guard let window, press?.clickCount == 2, clicks == 2,
              !window.styleMask.contains(.fullScreen) else { return }
        switch TitleBarDoubleClick(in: defaults) {
        case .zoom: window.performZoom(nil)
        case .minimize: window.performMiniaturize(nil)
        case .nothing: break
        }
    }
}

/// What a double click on a title bar does, chosen in the settings of macOS.
enum TitleBarDoubleClick {
    case zoom, minimize, nothing

    init(in defaults: UserDefaults) {
        switch defaults.string(forKey: "AppleActionOnDoubleClick") {
        case "Minimize": self = .minimize
        case "None": self = .nothing
        // Older systems know only this switch.
        case nil where defaults.bool(forKey: "AppleMiniaturizeOnDoubleClick"): self = .minimize
        // "Maximize", or "Fill", which apps cannot call and which looks the same.
        default: self = .zoom
        }
    }
}
