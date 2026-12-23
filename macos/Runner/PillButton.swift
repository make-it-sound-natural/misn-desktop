import Cocoa

/// A button with round ends, as on the pages of the app.
///
/// It takes the focus with Tab, whatever macOS is set to, and shows the focus
/// only to those who use the keyboard. One click is enough when another app is
/// in front.
final class PillButton: NSButton {
    enum Kind { case solid, soft }

    /// Room for the focus ring on each side of the pill.
    static let ringRoom: CGFloat = 5
    static let height: CGFloat = 42

    var onPress: () -> Void = {}

    private let kind: Kind
    private let label: CTLine
    /// Where the letters stand, from the top of the pill. On a whole point, or
    /// they are blurred.
    private let baseline: CGFloat
    private var hover = Glide()
    private var press = Glide()
    private var hasRing = false
    private let clock = FrameClock()

    init(_ title: String, kind: Kind, scale: CGFloat) {
        self.kind = kind
        let font = AppFont.of(size: 13.5 * scale, weight: .medium)
        label = CTLine.of(title, font: font)
        baseline = (Self.height / 2 + (font.ascender + font.descender) / 2).rounded(.down)
        super.init(frame: NSRect(
            x: 0,
            y: 0,
            width: label.width + 2 * (18 + Self.ringRoom),
            height: Self.height + 2 * Self.ringRoom
        ))
        self.title = title
        isBordered = false
        focusRingType = .none
        target = self
        action = #selector(pressed)
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// The button without the room for the ring.
    var pill: NSRect { bounds.insetBy(dx: Self.ringRoom, dy: Self.ringRoom) }

    @objc private func pressed() { onPress() }

    // MARK: - Pointer

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        pill.contains(convert(point, from: superview)) ? super.hitTest(point) : nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: pill,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self
        ))
    }

    override func mouseEntered(with event: NSEvent) { hover.isOn = true; move() }
    override func mouseExited(with event: NSEvent) { hover.isOn = false; move() }

    override func mouseDown(with event: NSEvent) { press.isOn = true; move() }

    override func mouseDragged(with event: NSEvent) {
        press.isOn = pill.contains(convert(event.locationInWindow, from: nil))
        move()
    }

    override func mouseUp(with event: NSEvent) {
        guard press.isOn else { return }
        press.isOn = false
        move()
        sendAction(action, to: target)
    }

    // MARK: - Keyboard

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor }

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

    /// Return presses the button that has the focus. AppKit would press the
    /// default button.
    override func keyDown(with event: NSEvent) {
        if ["\r", "\u{3}"].contains(event.charactersIgnoringModifiers) {
            performClick(nil)
        } else {
            super.keyDown(with: event)
        }
    }

    // MARK: - Drawing

    private func move() {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            _ = advance(.infinity)
        } else {
            clock.start()
        }
    }

    private func advance(_ seconds: Double) -> Bool {
        let moves = [hover.advance(seconds), press.advance(seconds)]
        needsDisplay = true
        return moves.contains(true)
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        let rest = kind == .solid ? palette.solid : palette.soft
        let over = kind == .solid ? palette.solid : palette.softOver

        let smaller = NSAffineTransform()
        smaller.translateX(by: bounds.midX, yBy: bounds.midY)
        smaller.scale(by: 1 - 0.04 * press.now)
        smaller.translateX(by: -bounds.midX, yBy: -bounds.midY)
        smaller.concat()

        rest.ground.mixed(with: over.ground, Double(hover.now)).setFill()
        outline(pill).fill()
        if hasRing {
            palette.ink.setStroke()
            let ring = outline(pill.insetBy(dx: -3.5, dy: -3.5))
            ring.lineWidth = 3
            ring.stroke()
        }
        label.draw(
            at: NSPoint(x: bounds.midX - label.width / 2, y: pill.minY + baseline),
            in: rest.ink.mixed(with: over.ink, Double(hover.now))
        )
    }

    private func outline(_ rect: NSRect) -> NSBezierPath {
        NSBezierPath(roundedRect: rect, xRadius: rect.height / 2, yRadius: rect.height / 2)
    }
}

/// A number that goes from 0 to 1 and back, within a moment.
struct Glide {
    static let duration = 0.12

    private(set) var now: CGFloat = 0
    var isOn = false {
        didSet {
            guard isOn != oldValue else { return }
            start = now
            time = 0
        }
    }
    private var start: CGFloat = 0
    private var time = 0.0

    /// Moves on by some seconds. Returns false once nothing moves any more.
    mutating func advance(_ seconds: Double) -> Bool {
        let end: CGFloat = isOn ? 1 : 0
        time += seconds
        let isMoving = time < Self.duration
        now = isMoving ? start + (end - start) * Self.ease.at(time / Self.duration) : end
        return isMoving
    }

    private static let ease = Ease(CGPoint(x: 0.25, y: 0.1), CGPoint(x: 0.25, y: 1))
}
