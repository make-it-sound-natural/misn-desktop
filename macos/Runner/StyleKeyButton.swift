import Cocoa

/// One of the keys 1 to 4 in the bubble. It takes a click without bringing the
/// app to the front.
final class StyleKeyButton: NSButton {
    var onPress: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }

    let tone: StyleTone
    /// Whether the text of this style stands in the other app. The view behind
    /// the keys draws a frame around it; here it is for VoiceOver.
    var isCurrent = false {
        didSet { setAccessibilityValue(isCurrent ? 1 : 0) }
    }

    private let hue: BubblePalette.Hue
    /// The fill while the pointer is on the key.
    private let hoverFill: NSColor
    private var isOver = false

    init(tone: StyleTone, palette: BubblePalette, font: NSFont) {
        self.tone = tone
        hue = palette.hue(tone)
        hoverFill = hue.solid.mixed(with: palette.ink, 0.2)
        super.init(frame: .zero)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.toggle)
        title = String(tone.digit)
        self.font = font
        isBordered = false
        target = self
        action = #selector(press)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { hover(true) }
    override func mouseExited(with event: NSEvent) { hover(false) }

    private func hover(_ isOver: Bool) {
        self.isOver = isOver
        needsDisplay = true
        onHover(isOver)
    }

    @objc private func press() { onPress() }

    override func draw(_ dirtyRect: NSRect) {
        if isHighlighted { shrink() }
        (isOver || isHighlighted ? hoverFill : hue.solid).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        let digit = NSAttributedString(string: title, attributes: [
            .font: font ?? .systemFont(ofSize: 13.5),
            .foregroundColor: hue.onSolid
        ])
        let size = digit.size()
        digit.draw(at: NSPoint(
            x: (bounds.width - size.width) / 2,
            y: (bounds.height - size.height) / 2
        ))
    }

    /// A pressed key is drawn a little smaller.
    private func shrink() {
        let transform = NSAffineTransform()
        transform.translateX(by: bounds.midX, yBy: bounds.midY)
        transform.scale(by: 0.92)
        transform.translateX(by: -bounds.midX, yBy: -bounds.midY)
        transform.concat()
    }
}
