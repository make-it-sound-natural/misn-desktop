import Cocoa

/// A quiet underlined question below the sentence, which is a button.
///
/// It takes the focus with Tab whatever macOS is set to, shows the focus only
/// to those who use the keyboard, and one click is enough when another app is
/// in front.
final class GuideLink: NSButton {
    /// Room for the focus ring around the words.
    static let ringRoom = NSSize(width: 6, height: 4)

    var onPress: () -> Void = {}

    private let letters: NSFont
    private let lines: [CTLine]
    private let lineHeight: CGFloat
    private(set) var hasRing = false

    /// The height of the words without the room for the ring.
    var textHeight: CGFloat { lineHeight * CGFloat(lines.count) }

    init(_ title: String, width: CGFloat, scale: CGFloat) {
        let style = TextBlock.Style.help(scale).fitting(title, into: width)
        letters = style.font
        lineHeight = style.font.pointSize * style.lineHeight
        lines = LineBreaker(
            title,
            font: style.font,
            isRightToLeft: title.startsRightToLeft
        ).balanced(in: width)
        super.init(frame: .zero)
        setFrameSize(NSSize(
            width: width + 2 * Self.ringRoom.width,
            height: textHeight + 2 * Self.ringRoom.height
        ))
        self.title = title
        isBordered = false
        focusRingType = .none
        target = self
        action = #selector(pressed)
        setAccessibilityRole(.link)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    @objc private func pressed() { onPress() }

    /// The place of the words.
    private var words: NSRect {
        let widest = lines.map(\.width).max() ?? 0
        return NSRect(
            x: (bounds.width - widest) / 2,
            y: Self.ringRoom.height,
            width: widest,
            height: textHeight
        ).insetBy(dx: -Self.ringRoom.width, dy: -Self.ringRoom.height)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        let above = letters.ascender.rounded()
        let below = -letters.descender.rounded()
        let baseline = above + ((lineHeight - above - below) / 2).rounded(.down)
        let pixels = window?.backingScaleFactor ?? 2
        for (index, line) in lines.enumerated() {
            let low = Self.ringRoom.height + CGFloat(index) * lineHeight + baseline
            let place = NSPoint(
                x: (bounds.width - line.width) / 2,
                y: (low * pixels).rounded() / pixels
            )
            line.draw(at: place, in: palette.dim)
            palette.dim.setFill()
            NSRect(x: place.x, y: place.y + 3, width: line.width, height: 1).fill()
        }
        if hasRing {
            palette.ink.setStroke()
            let ring = NSBezierPath(
                roundedRect: words.insetBy(dx: 1, dy: 1),
                xRadius: 6,
                yRadius: 6
            )
            ring.lineWidth = 2
            ring.stroke()
        }
    }

    // MARK: - Pointer

    /// A click here is meant for the link, not for moving the window.
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        words.contains(convert(point, from: superview)) ? super.hitTest(point) : nil
    }

    override func resetCursorRects() {
        addCursorRect(words, cursor: .pointingHand)
    }

    override func mouseDown(with event: NSEvent) {}

    override func mouseUp(with event: NSEvent) {
        guard words.contains(convert(event.locationInWindow, from: nil)) else { return }
        sendAction(action, to: target)
    }

    // MARK: - Keyboard

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor }

    /// Shows the focus, for a keyboard that has reached the window without a
    /// key press of its own.
    func showRing() {
        hasRing = true
        needsDisplay = true
    }

    override func becomeFirstResponder() -> Bool {
        hasRing = NSApp.currentEvent?.type == .keyDown
        needsDisplay = true
        return super.becomeFirstResponder()
    }

    override func resignFirstResponder() -> Bool {
        hasRing = false
        needsDisplay = true
        return super.resignFirstResponder()
    }

    override func keyDown(with event: NSEvent) {
        if ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers) {
            performClick(nil)
        } else {
            super.keyDown(with: event)
        }
    }
}
