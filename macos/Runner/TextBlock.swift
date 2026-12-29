import Cocoa

/// A few lines of text with the line height of the design.
///
/// `NSTextField` only breaks a line when it is full. Here a title gets lines of
/// about the same length, and no word stands alone in the last line.
final class TextBlock: NSView {
    struct Style {
        let font: NSFont
        /// The distance of two lines, as a multiple of the size of the font.
        let lineHeight: CGFloat
        let color: KeyPath<WindowPalette, NSColor>
    }

    private let style: Style
    private let lines: [CTLine]
    private let isRightToLeft: Bool
    private let isCentered: Bool

    private var lineHeight: CGFloat { style.font.pointSize * style.lineHeight }

    init(
        _ text: String,
        style: Style,
        width: CGFloat,
        isTitle: Bool = false,
        isRightToLeft: Bool = false,
        isCentered: Bool = false
    ) {
        self.style = style
        self.isRightToLeft = isRightToLeft
        self.isCentered = isCentered
        let breaker = LineBreaker(text, font: style.font, isRightToLeft: isRightToLeft)
        lines = isTitle ? breaker.balanced(in: width) : breaker.tidy(in: width)
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: 0))
        setFrameSize(NSSize(width: width, height: lineHeight * CGFloat(lines.count)))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(text)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let color = WindowPalette.matching(effectiveAppearance)[keyPath: style.color]
        // On whole pixels, or the letters are blurred.
        let pixels = window?.backingScaleFactor ?? 2
        for (index, line) in lines.enumerated() {
            let low = CGFloat(index) * lineHeight + baseline
            let spare = bounds.width - line.width
            line.draw(
                at: NSPoint(
                    x: isCentered ? spare / 2 : isRightToLeft ? spare : 0,
                    y: (low * pixels).rounded() / pixels
                ),
                in: color
            )
        }
    }

    /// Where the letters stand in a line: in the middle, with their height in
    /// whole points.
    private var baseline: CGFloat {
        let above = style.font.ascender.rounded()
        let below = -style.font.descender.rounded()
        return above + ((lineHeight - above - below) / 2).rounded(.down)
    }
}
