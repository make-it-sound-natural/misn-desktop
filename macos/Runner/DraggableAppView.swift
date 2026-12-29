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

/// The icon of the app beside the title of the guide.
final class DraggableAppIcon: DraggableAppView {
    static let side: CGFloat = 56
    /// Room for the outline around the icon.
    static let outline: CGFloat = 1

    /// `hint` says what the icon is good for.
    init(appURL: URL, hint: String) {
        let whole = Self.side + 2 * Self.outline
        super.init(appURL: appURL, frame: NSRect(x: 0, y: 0, width: whole, height: whole))
        toolTip = hint
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(appURL.deletingPathExtension().lastPathComponent)
        setAccessibilityHelp(hint)
    }

    override func draw(_ dirtyRect: NSRect) {
        WindowPalette.matching(effectiveAppearance).line.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 14, yRadius: 14).fill()
        drawIcon(in: bounds.insetBy(dx: Self.outline, dy: Self.outline))
    }
}

/// A row with the app, for a Mac whose list does not know the app yet.
final class DraggableAppPermissionView: DraggableAppView {
    static let preferredHeight: CGFloat = 104
    static let iconFrame = NSRect(x: 18, y: 28, width: 48, height: 48)
    static let titleFrame = NSRect(x: 82, y: 56, width: 406, height: 22)
    static let subtitleFrame = NSRect(x: 82, y: 20, width: 406, height: 34)

    private let title: String
    private let subtitle: String
    private let scale: CGFloat

    init(appURL: URL, title: String, subtitle: String, scale: CGFloat = 1) {
        self.title = title
        self.subtitle = subtitle
        // The row keeps its height.
        self.scale = min(scale, 1.15)
        super.init(appURL: appURL)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel(title)
        setAccessibilityHelp(subtitle)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        palette.soft.ground.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 20, yRadius: 20).fill()
        drawIcon(in: place(Self.iconFrame))
        NSGraphicsContext.current?.cgContext.setShouldSmoothFonts(false)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = isMirrored ? .right : .left
        title.draw(in: place(Self.titleFrame), withAttributes: [
            .font: AppFont.of(size: 13.5 * scale, weight: .medium),
            .foregroundColor: palette.ink,
            .paragraphStyle: paragraph
        ])
        subtitle.draw(in: place(Self.subtitleFrame), withAttributes: [
            .font: AppFont.of(size: 12 * scale, weight: .regular),
            .foregroundColor: palette.dim,
            .paragraphStyle: paragraph
        ])
    }

    /// In a text that runs from right to left the icon stands on the right.
    private var isMirrored: Bool { subtitle.startsRightToLeft }

    private func place(_ frame: NSRect) -> NSRect {
        guard isMirrored else { return frame }
        return NSRect(
            x: bounds.width - frame.maxX,
            y: frame.minY,
            width: frame.width,
            height: frame.height
        )
    }
}

/// A tile with the icon and the name of the app. All of it can be pulled into a
/// list.
final class DraggableAppTile: DraggableAppView {
    private static let iconSide: CGFloat = 48
    private static let margin: CGFloat = 18
    private static let gap: CGFloat = 16
    private static let leastHeight: CGFloat = 80

    private let isMirrored: Bool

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
        let name = TextBlock(
            appName,
            style: TextBlock.Style(
                font: AppFont.of(size: 13.5 * scale, weight: .medium),
                lineHeight: 1.45,
                color: \.ink
            ),
            width: width - 2 * Self.margin - Self.iconSide - Self.gap,
            isRightToLeft: isMirrored
        )
        // The tile says the name.
        name.setAccessibilityElement(false)
        let height = max(Self.leastHeight, (name.frame.height + 2 * 16).rounded(.up))
        setFrameSize(NSSize(width: width, height: height))
        let nameLeft = isMirrored ? Self.margin : Self.margin + Self.iconSide + Self.gap
        name.setFrameOrigin(NSPoint(x: nameLeft, y: ((height - name.frame.height) / 2).rounded()))
        addSubview(name)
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

    override func draw(_ dirtyRect: NSRect) {
        WindowPalette.matching(effectiveAppearance).soft.ground.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 20, yRadius: 20).fill()
        drawIcon(in: NSRect(
            x: isMirrored ? bounds.width - Self.margin - Self.iconSide : Self.margin,
            y: (bounds.height - Self.iconSide) / 2,
            width: Self.iconSide,
            height: Self.iconSide
        ))
    }
}
