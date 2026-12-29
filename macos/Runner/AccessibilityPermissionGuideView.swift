import Cocoa

/// What to do, the app to pull into the list, and a way to look again. It is
/// narrow enough to stand beside System Settings and as high as its texts need.
final class AccessibilityPermissionGuideView: NSView {
    private static let width: CGFloat = 320
    private static let margin: CGFloat = 20
    /// The page begins below the buttons of the window.
    private static let top: CGFloat = 54
    private static let bottom: CGFloat = 20
    private static var textWidth: CGFloat { width - 2 * margin }

    let tile: DraggableAppTile
    let checkAgain: PillButton

    private let note: TextBlock

    /// `scale` is the size of the texts in the app, 1 for the usual one.
    init(text: AccessibilityPermissionGuideText, appURL: URL, scale: CGFloat = 1) {
        // Arabic runs from right to left, and so does the whole guide.
        let isMirrored = text.instruction.startsRightToLeft
        func block(_ words: String, _ style: TextBlock.Style, isTitle: Bool = false) -> TextBlock {
            TextBlock(
                words,
                style: style,
                width: Self.textWidth,
                isTitle: isTitle,
                isRightToLeft: isMirrored
            )
        }
        let instruction = block(text.instruction, .heading(scale), isTitle: true)
        tile = DraggableAppTile(
            appURL: appURL,
            hint: text.instruction,
            width: Self.textWidth,
            scale: scale,
            isMirrored: isMirrored
        )
        let oldEntry = block(text.oldEntry, .small(scale))
        note = block(text.stillMissing, .alarm(scale))
        checkAgain = PillButton(text.checkAgain, kind: .solid, scale: scale)
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 0))

        var low = Self.top
        let parts: [(NSView, CGFloat)] = [(instruction, 0), (tile, 16), (oldEntry, 14), (note, 8)]
        for (part, gap) in parts {
            part.setFrameOrigin(NSPoint(x: Self.margin, y: (low + gap).rounded()))
            addSubview(part)
            low = part.frame.maxY
        }
        note.isHidden = true
        note.wantsLayer = true

        // The button stands where reading ends. Its frame has room for the ring.
        let ring = PillButton.ringRoom
        let left = isMirrored
            ? Self.margin - ring
            : Self.width - Self.margin + ring - checkAgain.frame.width
        checkAgain.setFrameOrigin(NSPoint(x: left.rounded(), y: (low + 14 - ring).rounded()))
        addSubview(checkAgain)
        low = checkAgain.frame.maxY - ring
        setFrameSize(NSSize(width: Self.width, height: (low + Self.bottom).rounded(.up)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        WindowPalette.matching(effectiveAppearance).raised.setFill()
        dirtyRect.fill()
    }

    /// Says that macOS has not given the permission yet. The room for these words
    /// is always there, so nothing moves but they.
    func showStillMissing() {
        note.showAsAlarm()
    }
}
