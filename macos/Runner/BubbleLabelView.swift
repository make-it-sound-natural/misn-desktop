import Cocoa

/// A few words in the bubble when there is nothing to choose, such as
/// «Context replaced».
final class BubbleLabelView: NSView {
    private let text: NSAttributedString
    private let left: CGFloat

    init(_ words: String, palette: BubblePalette, scale: CGFloat = 1, isMirrored: Bool = false) {
        let size = 13.5 * min(scale, 1.3)
        text = NSAttributedString(string: words, attributes: [
            .font: AppFont.of(size: size, weight: .medium),
            .foregroundColor: palette.ink
        ])
        left = isMirrored ? 20 : 5
        let width = text.size().width.rounded(.up) + 25
        super.init(frame: NSRect(x: 0, y: 0, width: width, height: BubbleView.disc))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        text.draw(from: left, inMiddleOf: bounds.height)
    }
}

extension NSAttributedString {
    /// Draws one line of a view that counts from its top. The letters stand in
    /// the middle of the height, not the uneven room that a font keeps around
    /// them.
    func draw(from left: CGFloat, inMiddleOf height: CGFloat) {
        guard length > 0,
              let font = attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        else { return }
        // Between the middle of the capitals and that of the small letters.
        let baseline = height / 2 + (font.capHeight + font.xHeight) / 4
        // Smoothed letters would be bolder than those in the window.
        NSGraphicsContext.current?.cgContext.setShouldSmoothFonts(false)
        draw(with: NSRect(x: left, y: baseline, width: 0, height: 0))
    }
}
