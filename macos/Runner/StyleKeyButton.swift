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
    private let ink: NSColor
    private let clock = FrameClock()
    private var isOver = false
    /// From 0 to 1: how much the pointer on the key has darkened its fill.
    private var shade = 0.0

    init(tone: StyleTone, palette: BubblePalette, font: NSFont) {
        self.tone = tone
        hue = palette.hue(tone)
        ink = palette.ink
        super.init(frame: .zero)
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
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
        if ReduceMotionObserver.isReduced {
            _ = advance(.infinity)
        } else {
            clock.start()
        }
        onHover(isOver)
    }

    private func advance(_ seconds: Double) -> Bool {
        let step = seconds / 0.12
        shade = isOver ? min(1, shade + step) : max(0, shade - step)
        needsDisplay = true
        return shade != (isOver ? 1 : 0)
    }

    @objc private func press() { onPress() }

    override func draw(_ dirtyRect: NSRect) {
        if isHighlighted { shrink() }
        hue.solid.mixed(with: ink, 0.2 * shade).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
        let digit = NSAttributedString(string: title, attributes: [
            .font: font ?? .systemFont(ofSize: 13.5),
            .foregroundColor: hue.onSolid
        ])
        digit.draw(
            from: (bounds.width - digit.size().width) / 2,
            inMiddleOf: bounds.height
        )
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
