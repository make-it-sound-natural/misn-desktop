import Cocoa

/// Draws the bubble: a disc with the mark, and after a rewrite the pill that
/// unfolds from it to the left or to the right.
///
/// The disc is always in the middle of the view and the view never changes its
/// size. So the window does not have to move while the pill opens, and nothing
/// can tremble.
final class BubbleView: NSView {
    static let disc: CGFloat = 54
    /// Room for the pill on each side of the disc.
    static let reach: CGFloat = 480
    /// Room for the shadow above and below.
    static let margin: CGFloat = 72
    static let size = NSSize(width: disc + 2 * reach, height: disc + 2 * margin)
    private static let markInset: CGFloat = 4
    private static let rimWidth: CGFloat = 0.5

    /// Clips the words while the pill opens.
    let pill = HoverView()
    /// Called when the pointer leaves the bubble.
    var onLeave: () -> Void {
        get { pill.onLeave }
        set { pill.onLeave = newValue }
    }
    private let mark: MarkView
    private let body = NSView()
    private let shade = NSView()
    /// Looks out from behind the pill by a hairline.
    private let rim = NSView()
    private var words: NSView?
    private var opensLeft = false
    private var motion = PillMotion()
    private let clock = FrameClock()

    init() {
        let side = Self.disc - 2 * Self.markInset
        mark = MarkView(frame: NSRect(x: 0, y: Self.markInset, width: side, height: side))
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        for view in [body, shade] {
            view.frame = bounds
            view.wantsLayer = true
        }
        rim.wantsLayer = true
        rim.layer?.cornerRadius = Self.disc / 2 + Self.rimWidth
        pill.wantsLayer = true
        pill.layer?.cornerRadius = Self.disc / 2
        pill.layer?.masksToBounds = true
        addSubview(body)
        for view in [shade, rim, pill] { body.addSubview(view) }
        pill.addSubview(mark)
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
        // Its name says what the signs show.
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        layOut()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Whether a point of the window lies on the bubble and not on the empty
    /// room around it.
    func contains(_ point: NSPoint) -> Bool {
        pill.frame.contains(convert(point, from: nil))
    }

    // MARK: - States

    func setGround(_ palette: BubblePalette) {
        pill.layer?.backgroundColor = palette.ground.cgColor
        rim.layer?.backgroundColor = palette.rim.cgColor
        let shadow = palette.shadow
        shade.layer?.shadowColor = shadow.color.cgColor
        shade.layer?.shadowOpacity = shadow.opacity
        shade.layer?.shadowRadius = shadow.radius
        shade.layer?.shadowOffset = CGSize(width: 0, height: -shadow.drop)
    }

    func show(_ pose: MarkPose, colors: MarkView.Colors, animated: Bool) {
        let wasSuccess = mark.pose == .success
        mark.show(pose, colors: colors, animated: animated)
        guard animated else { return }
        switch pose {
        case .success where wasSuccess: nudgeMark()
        case .success: bump()
        case .error: shake()
        case .running, .cancelled: break
        }
    }

    /// Unfolds with some words beside the mark.
    func unfold(_ view: NSView, toLeft: Bool, animated: Bool) {
        words?.removeFromSuperview()
        words = view
        opensLeft = toLeft
        pill.addSubview(view)
        motion.open(to: view.frame.width)
        layOut()
        move(animated)
    }

    /// Back to the disc of a new run, without a movement.
    func reset() {
        clock.stop()
        words?.removeFromSuperview()
        words = nil
        motion = PillMotion()
        mark.reset()
        layOut()
    }

    // MARK: - Short movements

    /// The bubble grows for a moment: the text has arrived.
    private func bump() {
        let animation = Self.keyframes([1, 1.14, 1].map { body.scaled($0) })
        animation.keyTimes = [0, 0.4, 1]
        let slows = CAMediaTimingFunction(name: .easeOut)
        animation.timingFunctions = [slows, slows]
        body.play(animation, after: 0.1)
    }

    /// The mark alone grows for a moment: another style has taken the place.
    private func nudgeMark() {
        let animation = Self.keyframes([1, 1.1, 1].map { mark.scaled($0) })
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        mark.play(animation)
    }

    /// The bubble shakes its head: something has failed.
    private func shake() {
        body.play(Self.keyframes([0, -4, 4, -4, 4, 0].map {
            CATransform3DMakeTranslation($0, 0, 0)
        }), after: 0.04)
    }

    private static func keyframes(_ steps: [CATransform3D]) -> CAKeyframeAnimation {
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = steps.map { NSValue(caTransform3D: $0) }
        animation.duration = 0.24
        return animation
    }

    // MARK: - Unfolding

    private func move(_ animated: Bool) {
        if animated {
            clock.start()
        } else {
            _ = advance(.infinity)
        }
    }

    private func advance(_ seconds: Double) -> Bool {
        let isMoving = motion.advance(seconds)
        layOut()
        return isMoving
    }

    private func layOut() {
        let room = words?.frame.width ?? 0
        let width = Self.disc + motion.width.rounded()
        let left = opensLeft ? Self.reach + Self.disc - width : Self.reach
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pill.frame = NSRect(x: left, y: Self.margin, width: width, height: Self.disc)
        rim.frame = pill.frame.insetBy(dx: -Self.rimWidth, dy: -Self.rimWidth)
        mark.frame.origin.x = Self.markInset + (opensLeft ? width - Self.disc : 0)
        words?.frame.origin.x = opensLeft ? width - Self.disc - room : Self.disc
        words?.alphaValue = motion.words
        shade.layer?.shadowPath = CGPath(
            roundedRect: pill.frame,
            cornerWidth: Self.disc / 2,
            cornerHeight: Self.disc / 2,
            transform: nil
        )
        CATransaction.commit()
    }
}

private extension NSView {
    /// Grown around its middle. AppKit puts the anchor of a layer into a corner.
    func scaled(_ scale: CGFloat) -> CATransform3D {
        let anchor = layer?.anchorPoint ?? .zero
        let left = (0.5 - anchor.x) * bounds.width
        let low = (0.5 - anchor.y) * bounds.height
        let back = CATransform3DMakeTranslation(-left, -low, 0)
        let grown = CATransform3DConcat(back, CATransform3DMakeScale(scale, scale, 1))
        return CATransform3DConcat(grown, CATransform3DMakeTranslation(left, low, 0))
    }

    func play(_ animation: CAAnimation, after delay: TimeInterval = 0) {
        guard let layer else { return }
        animation.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) + delay
        layer.add(animation, forKey: "movement")
    }
}

/// A view that tells when the pointer leaves it, also while another app is in
/// front.
final class HoverView: NSView {
    var onLeave: () -> Void = {}

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self
        ))
    }

    override func mouseExited(with event: NSEvent) { onLeave() }
}
