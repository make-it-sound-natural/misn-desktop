import Cocoa

/// The ring and the wave of the logo, alive: they move while a rewrite runs and
/// turn into a check mark, a line or an exclamation mark at its end.
final class MarkView: NSView {
    struct Colors {
        /// The six arcs, clockwise from the right.
        var ring: [NSColor]
        var wave: NSColor
        /// The one colour of a result.
        var result: NSColor
    }

    private(set) var pose = MarkPose.running
    private var motion = MarkMotion(at: .running)
    private var colors = Colors(ring: [], wave: .black, result: .black)
    private let clock = FrameClock()

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Whether something still moves.
    var isMoving: Bool { clock.isRunning }

    /// Turns into a pose from whatever is on screen; without `animated` it is
    /// there at once and stands still.
    func show(_ pose: MarkPose, colors: Colors, animated: Bool) {
        self.pose = pose
        self.colors = colors
        if animated {
            clock.start()
        } else {
            clock.stop()
            motion = MarkMotion(at: pose)
        }
        needsDisplay = true
    }

    /// Back to the start of a run, without a movement.
    func reset() {
        clock.stop()
        pose = .running
        motion = MarkMotion(at: .running)
        needsDisplay = true
    }

    func stop() {
        clock.stop()
    }

    private func advance(_ seconds: Double) -> Bool {
        needsDisplay = true
        return motion.advance(to: pose, seconds: seconds)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let scale = min(bounds.width, bounds.height) / MarkMotion.box
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.scaleBy(x: scale, y: scale)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for (index, color) in colors.ring.enumerated() {
            stroke(motion.arc(index), color, MarkMotion.ringWidth, in: context)
        }
        stroke(motion.line, colors.wave, MarkMotion.lineWidth, in: context)
        context.addPath(motion.dot)
        context.setFillColor(colors.result.cgColor)
        context.fillPath()
    }

    private func stroke(
        _ path: CGPath,
        _ color: NSColor,
        _ width: CGFloat,
        in context: CGContext
    ) {
        context.addPath(path)
        context.setStrokeColor(color.mixed(with: colors.result, motion.tint).cgColor)
        context.setLineWidth(width)
        context.strokePath()
    }
}
