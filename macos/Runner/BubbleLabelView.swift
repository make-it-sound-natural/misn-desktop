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

    override func draw(_ dirtyRect: NSRect) {
        text.draw(at: NSPoint(x: left, y: (bounds.height - text.size().height) / 2))
    }
}
