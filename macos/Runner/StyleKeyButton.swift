import Cocoa

/// One of the keys 1 to 4 in the bubble. It takes a click without bringing the
/// app to the front.
final class StyleKeyButton: NSButton {
    var onPress: () -> Void = {}
    var onHover: (Bool) -> Void = { _ in }

    private let hue: BubblePalette.Hue
    private var isOver = false

    init(tone: StyleTone, hue: BubblePalette.Hue, font: NSFont) {
        self.hue = hue
        super.init(frame: .zero)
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
        let fill = isOver || isHighlighted ? hue.solid.mixed(with: .black, 0.18) : hue.solid
        fill.setFill()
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
}
