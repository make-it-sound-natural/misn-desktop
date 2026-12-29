import Cocoa

/// The icon of the app on its white tile, which can be pulled into a list of
/// System Settings.
final class DraggableAppView: NSView, NSDraggingSource {
    /// The room of the shadow around the tile.
    private static let shadowRoom: CGFloat = 18

    /// The corners of the tile of an icon, for a tile of `side`.
    static func radius(_ side: CGFloat) -> CGFloat { side * 13 / 56 }

    let appURL: URL

    /// Called when a drag ends, with the place on the screen and with what the
    /// app under it has done. `[]` means that it has not taken the app.
    var onDrop: (NSPoint, NSDragOperation) -> Void = { _, _ in }
    /// Called when the pointer comes onto the tile or leaves it.
    var onHover: (Bool) -> Void = { _ in }

    private(set) var isUnderPointer = false {
        didSet {
            if isUnderPointer != oldValue { onHover(isUnderPointer) }
        }
    }

    /// The icon as it was drawn for the app. macOS 26 makes a version of its own
    /// for the Finder, which has another shape.
    private(set) lazy var icon = Bundle(url: appURL)?.image(forResource: "AppIcon")
        ?? NSWorkspace.shared.icon(forFile: appURL.path)

    init(appURL: URL, side: CGFloat) {
        self.appURL = appURL
        let whole = side + 2 * Self.shadowRoom
        super.init(frame: NSRect(x: 0, y: 0, width: whole, height: whole))
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(appURL.deletingPathExtension().lastPathComponent)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    /// The tile without the room of its shadow.
    var tile: NSRect { bounds.insetBy(dx: Self.shadowRoom, dy: Self.shadowRoom) }

    /// Puts the tile at a place in the view around.
    func move(to place: NSRect) {
        setFrameOrigin(NSPoint(x: place.minX - Self.shadowRoom, y: place.minY - Self.shadowRoom))
    }

    func pasteboardItem() -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(appURL.absoluteString, forType: .fileURL)
        return item
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let radius = Self.radius(tile.width)
        let shape = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)
        drawShadow(alpha: isDark ? 0.45 : 0.2, down: 8, blur: 18)
        drawShadow(alpha: isDark ? 0.4 : 0.16, down: 2, blur: 4)
        NSColor.white.setFill()
        shape.fill()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        // The icon has empty room around it for a shadow: the tile takes 800 of
        // 1024 parts.
        let room = tile.width * (1024 / 800 - 1) / 2
        icon.draw(in: tile.insetBy(dx: -room, dy: -room))
        NSGraphicsContext.restoreGraphicsState()
        guard !isDark else { return }
        NSColor.hex(0xC3C8CD).setStroke()
        let rim = NSBezierPath(
            roundedRect: tile.insetBy(dx: 0.5, dy: 0.5),
            xRadius: radius - 0.5,
            yRadius: radius - 0.5
        )
        rim.stroke()
    }

    /// A soft shadow `down` below the tile, as wide at its edge as `blur`.
    ///
    /// Drawn as shapes of its own: the offset of `NSShadow` counts upward or
    /// downward depending on the context, and the picture of the drag and the
    /// window are drawn in different ones.
    private func drawShadow(alpha: CGFloat, down: CGFloat, blur: CGFloat) {
        let steps = Int(blur)
        // So much in each step that all of them together make `alpha`.
        NSColor.black.withAlphaComponent(1 - pow(1 - alpha, 1 / CGFloat(steps))).setFill()
        for step in 0..<steps {
            let spread = CGFloat(step) + 0.5 - blur / 2
            let rect = tile.offsetBy(dx: 0, dy: down).insetBy(dx: -spread, dy: -spread)
            let radius = Self.radius(tile.width) + spread
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
        }
    }

    // MARK: - Pointer

    /// Only the tile is there, not the room of its shadow.
    override func hitTest(_ point: NSPoint) -> NSView? {
        tile.contains(convert(point, from: superview)) ? self : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer(in: tile)
    }

    override func mouseEntered(with event: NSEvent) { isUnderPointer = true }
    override func mouseExited(with event: NSEvent) { isUnderPointer = false }

    /// macOS may keep the arrow while another app is in front.
    override func resetCursorRects() {
        addCursorRect(tile, cursor: .openHand)
    }

    // MARK: - Dragging

    /// The app is pulled here, not the window.
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDragged(with event: NSEvent) {
        let draggingItem = NSDraggingItem(pasteboardWriter: pasteboardItem())
        draggingItem.setDraggingFrame(bounds, contents: picture())
        beginDraggingSession(with: [draggingItem], event: event, source: self)
    }

    func draggingSession(
        _ session: NSDraggingSession,
        sourceOperationMaskFor context: NSDraggingContext
    ) -> NSDragOperation {
        .copy
    }

    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool {
        true
    }

    /// Only the dashed place stays while the app is on its way.
    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        alphaValue = 0
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        alphaValue = 1
        // No exit is heard while the drag has the mouse.
        isUnderPointer = false
        onDrop(screenPoint, operation)
    }

    /// The view as it looks now.
    private func picture() -> NSImage {
        let image = NSImage(size: bounds.size)
        if let rep = bitmapImageRepForCachingDisplay(in: bounds) {
            cacheDisplay(in: bounds, to: rep)
            image.addRepresentation(rep)
        }
        return image
    }
}
