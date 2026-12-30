import Cocoa
import XCTest

/// A window that never comes to the screen, says about itself what a test needs,
/// and notes what it is asked to do.
final class SpyWindow: NSWindow {
    enum Command {
        case hide, restore, activate, keyAndFront, drag, zoom, minimize
    }

    var isShown = false
    var fillsScreen = false
    var isMinimized = false
    private(set) var asked: [Command] = []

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

    override var isMiniaturized: Bool { isMinimized }

    override func orderOut(_ sender: Any?) {
        asked.append(.hide)
        isShown = false
    }

    override func deminiaturize(_ sender: Any?) {
        asked.append(.restore)
        isMinimized = false
    }

    func activate() { asked.append(.activate) }

    override func makeKeyAndOrderFront(_ sender: Any?) {
        asked.append(.keyAndFront)
        isShown = true
    }

    override var styleMask: NSWindow.StyleMask {
        get { fillsScreen ? super.styleMask.union(.fullScreen) : super.styleMask }
        set { super.styleMask = newValue }
    }

    override func performDrag(with event: NSEvent) { asked.append(.drag) }
    override func performZoom(_ sender: Any?) { asked.append(.zoom) }
    override func performMiniaturize(_ sender: Any?) { asked.append(.minimize) }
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

extension NSView {
    /// The view as it is drawn, with two pixels for each point.
    func picture() throws -> NSBitmapImageRep {
        layoutSubtreeIfNeeded()
        let picture = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(bounds.width * 2),
            pixelsHigh: Int(bounds.height * 2),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ))
        picture.size = bounds.size
        cacheDisplay(in: bounds, to: picture)
        return picture
    }
}

extension NSBitmapImageRep {
    /// Whether the picture has this colour at a point, counted from the top left
    /// corner.
    func shows(_ color: NSColor, at point: NSPoint) -> Bool {
        guard let shown = colorAt(x: Int(point.x * 2), y: Int(point.y * 2)),
              let wanted = color.usingColorSpace(.sRGB),
              shown.alphaComponent > 0.98 else { return false }
        // The numbers in the picture are those of sRGB, whatever it is called.
        return abs(shown.redComponent - wanted.redComponent) < 0.01
            && abs(shown.greenComponent - wanted.greenComponent) < 0.01
            && abs(shown.blueComponent - wanted.blueComponent) < 0.01
    }

    /// Whether nothing is drawn at a point.
    func isEmpty(at point: NSPoint) -> Bool {
        (colorAt(x: Int(point.x * 2), y: Int(point.y * 2))?.alphaComponent ?? 0) < 0.02
    }
}
