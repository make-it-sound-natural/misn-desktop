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
    static let margin: CGFloat = 60
    static let size = NSSize(width: disc + 2 * reach, height: disc + 2 * margin)
    private static let markInset: CGFloat = 4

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
        pill.wantsLayer = true
        pill.layer?.cornerRadius = Self.disc / 2
        pill.layer?.masksToBounds = true
        addSubview(body)
        body.addSubview(shade)
        body.addSubview(pill)
        pill.addSubview(mark)
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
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
        pill.layer?.borderWidth = 0.5
        pill.layer?.borderColor = palette.ink.withAlphaComponent(0.15).cgColor
        shade.layer?.shadowColor = NSColor.black.cgColor
        shade.layer?.shadowOpacity = 0.26
        shade.layer?.shadowRadius = 14
        shade.layer?.shadowOffset = CGSize(width: 0, height: -8)
    }

    func show(_ pose: MarkPose, colors: MarkView.Colors, animated: Bool) {
        mark.show(pose, colors: colors, animated: animated)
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

    /// The bubble grows a little for a moment: something has arrived.
    func bump() {
        let grown = CATransform3DMakeScale(1.08, 1.08, 1)
        animate([CATransform3DIdentity, aroundDisc(grown), CATransform3DIdentity])
    }

    /// The bubble shakes its head: something has failed.
    func shake() {
        animate([0, -5, 4, -2, 0].map { CATransform3DMakeTranslation($0, 0, 0) })
    }

    private func animate(_ steps: [CATransform3D]) {
        let animation = CAKeyframeAnimation(keyPath: "transform")
        animation.values = steps.map { NSValue(caTransform3D: $0) }
        animation.duration = 0.24
        animation.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        body.layer?.add(animation, forKey: "body")
    }

    /// The same transform with its centre in the middle of the disc.
    private func aroundDisc(_ transform: CATransform3D) -> CATransform3D {
        let anchor = body.layer?.anchorPoint ?? .zero
        let left = bounds.midX - anchor.x * bounds.width
        let low = bounds.midY - anchor.y * bounds.height
        let back = CATransform3DConcat(
            CATransform3DMakeTranslation(-left, -low, 0),
            transform
        )
        return CATransform3DConcat(back, CATransform3DMakeTranslation(left, low, 0))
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
