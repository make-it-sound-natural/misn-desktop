import Cocoa

/// Something that stands for the app and can be pulled into a list of System
/// Settings.
class DraggableAppView: NSView, NSDraggingSource {
    let appURL: URL

    /// The icon as it was drawn for the app. macOS 26 makes a version of its own
    /// for the Finder, which has another shape.
    private(set) lazy var icon = Bundle(url: appURL)?.image(forResource: "AppIcon")
        ?? NSWorkspace.shared.icon(forFile: appURL.path)

    init(appURL: URL, frame: NSRect = .zero) {
        self.appURL = appURL
        super.init(frame: frame)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func pasteboardItem() -> NSPasteboardItem {
        let item = NSPasteboardItem()
        item.setString(appURL.absoluteString, forType: .fileURL)
        return item
    }

    /// Draws the white tile of the icon into `tile`. The icon has empty room
    /// around it for a shadow: the tile takes 800 of 1024 parts.
    func drawIcon(in tile: NSRect) {
        NSGraphicsContext.saveGraphicsState()
        let radius = tile.width * 13 / 56
        NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius).addClip()
        let room = tile.width * (1024 / 800 - 1) / 2
        icon.draw(in: tile.insetBy(dx: -room, dy: -room))
        NSGraphicsContext.restoreGraphicsState()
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

    /// The view fades while the app is on its way.
    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        alphaValue = 0.4
    }

    func draggingSession(
        _ session: NSDraggingSession,
        endedAt screenPoint: NSPoint,
        operation: NSDragOperation
    ) {
        alphaValue = 1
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

/// A tile with the icon and the name of the app. All of it can be pulled into a
/// list, and it looks like that: it has an outline, a shadow, the dots of a
/// handle, and an arrow to the list.
final class DraggableAppTile: DraggableAppView {
    private static let iconSide: CGFloat = 44
    private static let padding: CGFloat = 12
    /// The room of the arrow on one side and of the dots on the other.
    private static let slot: CGFloat = 16
    private static let gap: CGFloat = 8
    private static let leastHeight: CGFloat = 80
    private static let outline: CGFloat = 1.5

    /// The side where System Settings is, or nil while there is no window.
    var arrow: GuideArrow? {
        didSet {
            if arrow != oldValue { needsDisplay = true }
        }
    }

    private let isMirrored: Bool

    /// The dots take the side that the arrow leaves free, and without an arrow
    /// the side where reading ends.
    var gripSide: GuideArrow {
        switch arrow {
        case .left: return .right
        case .right: return .left
        case nil: return isMirrored ? .left : .right
        }
    }

    /// `hint` says what the tile is good for. It is as high as the name needs.
    init(
        appURL: URL,
        hint: String,
        width: CGFloat,
        scale: CGFloat = 1,
        isMirrored: Bool = false
    ) {
        self.isMirrored = isMirrored
        super.init(appURL: appURL)
        let appName = appURL.deletingPathExtension().lastPathComponent
        // Where the icon or the name begins, from either edge.
        let inset = Self.padding + Self.slot + Self.gap
        let name = TextBlock(
            appName,
            style: TextBlock.Style(
                font: AppFont.of(size: 13.5 * scale, weight: .medium),
                lineHeight: 1.45,
                color: \.ink
            ),
            width: width - 2 * inset - Self.iconSide - Self.gap,
            isRightToLeft: isMirrored
        )
        // The tile says the name.
        name.setAccessibilityElement(false)
        let height = max(Self.leastHeight, (name.frame.height + 2 * 16).rounded(.up))
        setFrameSize(NSSize(width: width, height: height))
        let nameLeft = isMirrored ? inset : inset + Self.iconSide + Self.gap
        name.setFrameOrigin(NSPoint(x: nameLeft, y: ((height - name.frame.height) / 2).rounded()))
        addSubview(name)
        wantsLayer = true
        let drop = NSShadow()
        drop.shadowColor = NSColor.black.withAlphaComponent(0.18)
        drop.shadowOffset = NSSize(width: 0, height: -2)
        drop.shadowBlurRadius = 6
        shadow = drop
        toolTip = hint
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(appName)
        setAccessibilityHelp(hint)
    }

    /// The name is a part of the tile: pulling it pulls the app.
    override func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    /// macOS may keep the arrow while another app is in front.
    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        let half = Self.outline / 2
        let shape = NSBezierPath(
            roundedRect: bounds.insetBy(dx: half, dy: half),
            xRadius: 20,
            yRadius: 20
        )
        palette.soft.ground.setFill()
        shape.fill()
        palette.edge.setStroke()
        shape.lineWidth = Self.outline
        shape.stroke()
        let inset = Self.padding + Self.slot + Self.gap
        drawIcon(in: NSRect(
            x: isMirrored ? bounds.width - inset - Self.iconSide : inset,
            y: (bounds.height - Self.iconSide) / 2,
            width: Self.iconSide,
            height: Self.iconSide
        ))
        if let arrow { drawArrow(to: arrow, in: palette.ink) }
        drawGrip(in: palette.dim)
    }

    private func middle(of side: GuideArrow) -> NSPoint {
        let edge = Self.padding + Self.slot / 2
        return NSPoint(x: side == .left ? edge : bounds.width - edge, y: bounds.midY)
    }

    /// Drawn as lines, so no language turns it around.
    private func drawArrow(to side: GuideArrow, in color: NSColor) {
        let center = middle(of: side)
        let way: CGFloat = side == .left ? -1 : 1
        let tip = NSPoint(x: center.x + 7 * way, y: center.y)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: center.x - 7 * way, y: center.y))
        path.line(to: tip)
        path.move(to: NSPoint(x: tip.x - 5 * way, y: center.y + 5))
        path.line(to: tip)
        path.line(to: NSPoint(x: tip.x - 5 * way, y: center.y - 5))
        path.lineWidth = 2
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }

    /// Two columns of three dots.
    private func drawGrip(in color: NSColor) {
        let center = middle(of: gripSide)
        color.setFill()
        for column: CGFloat in [-2.5, 2.5] {
            for row: CGFloat in [-5, 0, 5] {
                let dot = NSRect(x: center.x + column, y: center.y + row, width: 0, height: 0)
                    .insetBy(dx: -1.25, dy: -1.25)
                NSBezierPath(ovalIn: dot).fill()
            }
        }
    }
}
