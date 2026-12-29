import Cocoa

/// The app half pulled out of its place, an arrow to the list, and one sentence.
/// Below it stands a link, or what to do about an old copy. The window is as
/// high as its words need.
final class PermissionGuideView: NSView {
    /// What the window says.
    enum Step {
        /// Drag the app into the list.
        case start
        /// The app is in the list, and has to be turned on.
        case turnOn
        /// The list has an entry of another build, which looks turned on.
        case oldEntry
        /// macOS has given the permission.
        case granted
    }

    static let width: CGFloat = 240
    private static let margin: CGFloat = 20
    /// The stage begins below the button of the window.
    private static let top: CGFloat = 40
    private static let bottom: CGFloat = 18
    private static var textWidth: CGFloat { width - 2 * margin }
    /// Where the icon rests in its place, and how large it is.
    private static let side: CGFloat = 92
    private static let slot = NSRect(x: (width - side) / 2, y: top, width: side, height: side)
    private static let signSize = NSSize(width: 28, height: 20)
    /// How far the icon leans out of its place toward the list.
    static let lean: CGFloat = 12

    let icon: DraggableAppView
    let link: GuideLink

    var step = Step.start {
        didSet {
            guard step != oldValue else { return }
            build()
            stopPulling()
            place()
        }
    }

    /// The side where System Settings is, or nil while there is no window.
    var arrow: GuideArrow? {
        didSet {
            guard arrow != oldValue else { return }
            needsDisplay = true
            place()
        }
    }

    private let text: PermissionGuideText
    private let scale: CGFloat
    private let isCalm: () -> Bool
    private var blocks: [TextBlock] = []
    private var pull = GuidePull()
    private var isPulling = false
    private let clock = FrameClock()

    /// `scale` is the size of the texts in the app, 1 for the usual one.
    init(
        text: PermissionGuideText,
        appURL: URL,
        scale: CGFloat = 1,
        isCalm: @escaping () -> Bool = { ReduceMotionObserver.isReduced }
    ) {
        self.text = text
        self.scale = scale
        self.isCalm = isCalm
        icon = DraggableAppView(appURL: appURL, side: Self.side)
        link = GuideLink(text.link, width: Self.textWidth, scale: scale)
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 0))
        icon.setAccessibilityHelp(text.drag)
        icon.onHover = { [weak self] _ in self?.runPull() }
        addSubview(icon)
        addSubview(link)
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
        build()
        place()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    /// The words that the window shows now, as VoiceOver is to hear them.
    var words: String {
        blocks.compactMap { $0.accessibilityValue() as? String }.joined(separator: " ")
    }

    // MARK: - Words

    private var sentence: String {
        switch step {
        case .start: return text.drag
        case .turnOn: return text.turnOn
        case .oldEntry: return text.oldEntryTitle
        case .granted: return text.granted
        }
    }

    /// Puts the words of the step below the stage, and takes their height.
    private func build() {
        blocks.forEach { $0.removeFromSuperview() }
        blocks = []
        let isRightToLeft = text.drag.startsRightToLeft
        func add(_ words: String, _ style: TextBlock.Style, top: CGFloat, isTitle: Bool) -> CGFloat {
            let block = TextBlock(
                words,
                style: style.fitting(words, into: Self.textWidth),
                width: Self.textWidth,
                isTitle: isTitle,
                isRightToLeft: isRightToLeft,
                isCentered: true
            )
            block.setFrameOrigin(NSPoint(x: Self.margin, y: top.rounded(.up)))
            addSubview(block)
            blocks.append(block)
            return block.frame.maxY
        }
        var low = add(sentence, .sentence(scale), top: Self.slot.maxY + 20, isTitle: true)
        // The link stays as room once it has nothing to say, so that the window
        // does not jump right before it goes.
        link.isHidden = step == .oldEntry || step == .granted
        if step == .oldEntry {
            low = add(text.oldEntry, .help(scale), top: low + 6, isTitle: false)
        } else {
            let top = (low + 8 * scale).rounded(.up)
            link.setFrameOrigin(NSPoint(
                x: Self.margin - GuideLink.ringRoom.width,
                y: top - GuideLink.ringRoom.height
            ))
            low = top + link.textHeight
        }
        setFrameSize(NSSize(width: Self.width, height: (low + Self.bottom).rounded(.up)))
        needsDisplay = true
    }

    // MARK: - The stage

    /// The way of the icon out of its place: to the left is negative.
    private var offset: CGFloat {
        guard step != .granted, let arrow else { return 0 }
        return arrow == .left ? -pull.offset : pull.offset
    }

    private func place() {
        icon.move(to: Self.slot.offsetBy(dx: offset, dy: 0))
    }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        palette.raised.setFill()
        dirtyRect.fill()
        if step != .granted {
            drawPlace(in: palette.edge)
        }
        // The sign stands on the side of System Settings.
        let origin = NSPoint(
            x: arrow == .right ? Self.width - 18 - Self.signSize.width : 18,
            y: Self.slot.minY + 36
        )
        if step == .granted {
            drawCheck(at: origin, in: palette.ok)
        } else if let arrow {
            drawArrow(at: origin, to: arrow, in: palette.ink)
        }
    }

    /// The dashed place that the icon is pulled out of.
    private func drawPlace(in color: NSColor) {
        let radius = DraggableAppView.radius(Self.side)
        let shape = NSBezierPath(
            roundedRect: Self.slot.insetBy(dx: 0.75, dy: 0.75),
            xRadius: radius - 0.75,
            yRadius: radius - 0.75
        )
        shape.lineWidth = 1.5
        shape.setLineDash([4, 3], count: 2, phase: 0)
        color.setStroke()
        shape.stroke()
    }

    /// Drawn as lines, so no language turns it around.
    private func drawArrow(at origin: NSPoint, to side: GuideArrow, in color: NSColor) {
        // For the left side; the right one is its mirror image.
        func point(_ x: CGFloat, _ y: CGFloat) -> NSPoint {
            let across = side == .left ? x : Self.signSize.width - x
            return NSPoint(x: origin.x + across, y: origin.y + y)
        }
        let path = NSBezierPath()
        path.move(to: point(26, 10))
        path.line(to: point(3, 10))
        path.move(to: point(10.5, 2.5))
        path.line(to: point(3, 10))
        path.line(to: point(10.5, 17.5))
        stroke(path, in: color)
    }

    private func drawCheck(at origin: NSPoint, in color: NSColor) {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: origin.x + 6, y: origin.y + 10.5))
        path.line(to: NSPoint(x: origin.x + 11.5, y: origin.y + 16))
        path.line(to: NSPoint(x: origin.x + 22, y: origin.y + 4.5))
        stroke(path, in: color)
    }

    private func stroke(_ path: NSBezierPath, in color: NSColor) {
        path.lineWidth = 3
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        color.setStroke()
        path.stroke()
    }

    // MARK: - Motion

    /// Moves the icon toward the list a few times, unless macOS asks for less
    /// motion.
    func startPulling() {
        guard step == .start else { return }
        pull = GuidePull()
        isPulling = true
        runPull()
    }

    /// Puts the icon back to rest.
    func stopPulling() {
        isPulling = false
        pull = GuidePull()
        clock.stop()
    }

    /// Runs the motion, or holds it while the pointer is on the icon.
    private func runPull() {
        if isPulling && !icon.isUnderPointer && !isCalm() {
            clock.start()
        } else {
            clock.stop()
        }
    }

    /// Moves on by some seconds. Returns false once nothing moves any more.
    @discardableResult
    func advance(_ seconds: Double) -> Bool {
        guard isPulling, !icon.isUnderPointer, !isCalm() else { return false }
        isPulling = pull.advance(seconds)
        place()
        return isPulling
    }
}

/// The icon moves toward the list three times and then rests.
struct GuidePull {
    static let wait = 1.0
    static let cycle = 2.4
    static let count = 3.0

    /// How far the icon is out of its place.
    private(set) var offset = PermissionGuideView.lean
    private var time = 0.0

    /// Moves on by some seconds. Returns false once nothing moves any more.
    mutating func advance(_ seconds: Double) -> Bool {
        time += seconds
        let since = time - Self.wait
        let isOver = since >= Self.count * Self.cycle
        let share = since < 0 || isOver ? 0 : since.truncatingRemainder(dividingBy: Self.cycle)
            / Self.cycle
        // Out in the first 28 percent, back until 60, and a rest.
        let out: CGFloat
        switch share {
        case ..<0.28: out = Self.ease.at(share / 0.28)
        case ..<0.6: out = 1 - Self.ease.at((share - 0.28) / 0.32)
        default: out = 0
        }
        offset = PermissionGuideView.lean * (1 + out)
        return !isOver
    }

    private static let ease = Ease(CGPoint(x: 0.4, y: 0), CGPoint(x: 0.2, y: 1))
}
