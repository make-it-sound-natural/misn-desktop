import Cocoa

/// The part of the bubble that unfolds after a rewrite: the name of the style
/// and the keys ⌥1 to ⌥4, each in the colour of its style. A style without a name
/// has no key; the others move together and keep their digits.
final class StyleKeysView: NSView {
    /// Called with the style whose key was clicked.
    var onPick: (StyleTone) -> Void = { _ in }

    private(set) var current: StyleTone
    private let names: [StyleTone: String]
    /// The styles that have a key, in the order of the keys.
    private let tones: [StyleTone]
    private let palette: BubblePalette
    private let metrics: Metrics
    private let isMirrored: Bool
    private let clock = FrameClock()
    private var motion: StyleMotion
    private var keys: [StyleKeyButton] = []
    /// Marks the key of the current style.
    private let marker: KeyMarkerView
    private var hovered: StyleTone?

    /// - Parameter isMirrored: The bubble stands at the right edge of the
    ///   screen and unfolds to the left.
    init(
        current: StyleTone,
        names: [StyleTone: String],
        palette: BubblePalette,
        scale: CGFloat = 1,
        isMirrored: Bool = false
    ) {
        self.current = current
        self.names = names
        tones = StyleTone.allCases.filter { names[$0] != nil }
        self.palette = palette
        self.isMirrored = isMirrored
        metrics = Metrics(names: Array(names.values), scale: scale)
        motion = StyleMotion(at: current, among: tones)
        marker = KeyMarkerView(color: palette.ink)
        super.init(frame: NSRect(x: 0, y: 0, width: metrics.width, height: Metrics.height))
        clock.step = { [weak self] seconds in self?.advance(seconds) ?? false }
        for (index, tone) in tones.enumerated() { addKey(tone, at: index) }
        addSubview(marker)
        placeMarker()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    /// Marks another style; the frame slides to its key.
    func select(_ tone: StyleTone, animated: Bool) {
        current = tone
        hovered = nil
        for key in keys { key.isCurrent = key.tone == tone }
        settle(animated: animated)
    }

    private func addKey(_ tone: StyleTone, at index: Int) {
        let key = StyleKeyButton(tone: tone, palette: palette, font: metrics.digitFont)
        key.frame = keyFrame(at: Double(index))
        key.setAccessibilityLabel(names[tone] ?? tone.rawValue)
        key.isCurrent = tone == current
        key.onPress = { [weak self] in self?.onPick(tone) }
        key.onHover = { [weak self] isOver in self?.hover(tone, isOver) }
        keys.append(key)
        addSubview(key)
    }

    private func hover(_ tone: StyleTone, _ isOver: Bool) {
        if isOver {
            hovered = tone
        } else if hovered == tone {
            hovered = nil
        }
        settle(animated: !ReduceMotionObserver.isReduced)
    }

    private func settle(animated: Bool) {
        motion.go(to: current, naming: hovered ?? current)
        clock.run(animated: animated)
    }

    private func advance(_ seconds: Double) -> Bool {
        let isMoving = motion.advance(seconds)
        placeMarker()
        needsDisplay = true
        return isMoving
    }

    private func placeMarker() {
        marker.frame = keyFrame(at: motion.frame)
            .insetBy(dx: -KeyMarkerView.distance, dy: -KeyMarkerView.distance)
    }

    // MARK: - Drawing

    /// Where ⌥ stands, the keys follow it. When the bubble opens to the left the
    /// name and the keys change places; the keys keep their order.
    private var optionLeft: CGFloat {
        isMirrored ? Metrics.outerPadding : metrics.keysLeft
    }

    private func keyFrame(at index: Double) -> NSRect {
        let first = optionLeft + Metrics.optionWidth + Metrics.keyGap
        return NSRect(
            x: first + CGFloat(index) * (metrics.key + Metrics.keyGap),
            y: (Metrics.height - metrics.key) / 2,
            width: metrics.key,
            height: metrics.key
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        for (tone, share) in motion.names where share > 0 {
            let color = palette.hue(tone).ink.withAlphaComponent(CGFloat(share))
            let text = Metrics.text(names[tone] ?? "", metrics.nameFont, color)
            let edge = Metrics.innerPadding
            let left = isMirrored ? bounds.width - edge - text.size().width : edge
            text.draw(from: left, inMiddleOf: Metrics.height)
        }
        let option = Metrics.text("⌥", metrics.optionFont, palette.dim)
        option.draw(
            from: optionLeft + (Metrics.optionWidth - option.size().width) / 2,
            inMiddleOf: Metrics.height
        )
    }
}

/// The frame around the key of the current style. It slides over the keys and
/// lets every click through to them.
private final class KeyMarkerView: NSView {
    /// From the edge of the key to the outer edge of the frame.
    static let distance: CGFloat = 4

    private let color: NSColor

    init(color: NSColor) {
        self.color = color
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let line = NSBezierPath(
            roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 11, yRadius: 11
        )
        line.lineWidth = 2
        color.setStroke()
        line.stroke()
    }
}

extension StyleKeysView {
    /// Sizes that follow from the words and from the text size of the app.
    struct Metrics {
        static let height: CGFloat = 54
        static let innerPadding: CGFloat = 5
        static let outerPadding: CGFloat = 16
        static let optionWidth: CGFloat = 16
        static let keyGap: CGFloat = 8
        static let nameGap: CGFloat = 14

        let nameFont: NSFont
        /// Rubik has no sign for this key. As a stand-in AppKit would take one
        /// that is much thinner than the names and the digits.
        let optionFont: NSFont
        let digitFont: NSFont
        let key: CGFloat
        let keysLeft: CGFloat
        let width: CGFloat

        /// - Parameters:
        ///   - names: Of the styles that have a key.
        ///   - scale: The size of the menu text divided by its default.
        init(names: [String], scale: CGFloat) {
            let grown = min(scale, 1.3)
            let size = 13.5 * grown
            nameFont = AppFont.of(size: size, weight: .medium)
            optionFont = .systemFont(ofSize: size, weight: .medium)
            digitFont = AppFont.of(size: size, weight: .semibold)
            key = 10 + 14 * grown
            let font = nameFont
            // The widest name counts, so the keys never move.
            let widest = names.map { Self.text($0, font, .black).size().width }.max() ?? 0
            keysLeft = Self.innerPadding + widest.rounded(.up) + Self.nameGap
            let keys = CGFloat(names.count) * (key + Self.keyGap)
            width = keysLeft + Self.optionWidth + keys + Self.outerPadding
        }

        static func text(_ words: String, _ font: NSFont, _ color: NSColor) -> NSAttributedString {
            NSAttributedString(string: words, attributes: [.font: font, .foregroundColor: color])
        }
    }
}
