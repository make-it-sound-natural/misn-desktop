import Cocoa

/// `NSString` draws as well, but it moves the letters to a place of its own.
extension CTLine {
    var width: CGFloat { CGFloat(CTLineGetTypographicBounds(self, nil, nil, nil)) }

    /// Draws the letters in a view that counts from the top. They stand on
    /// `place`.
    func draw(at place: NSPoint, in color: NSColor) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(color.cgColor)
        context.setShouldSmoothFonts(false)
        context.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
        context.textPosition = place
        CTLineDraw(self, context)
    }

    /// A line in one font. The colour comes when it is drawn.
    static func of(_ text: String, font: NSFont) -> CTLine {
        CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [
            .font: font,
            .colorFromContext: true
        ]))
    }
}

extension NSAttributedString.Key {
    /// The one who draws the letters knows their colour.
    static let colorFromContext = Self(kCTForegroundColorFromContextAttributeName as String)
}

extension String {
    /// Whether the first letter belongs to a script that runs from right to left.
    var startsRightToLeft: Bool {
        guard let letter = unicodeScalars.first(where: \.properties.isAlphabetic) else {
            return false
        }
        // Hebrew and Arabic, and the ready forms of their letters.
        return (0x0590...0x08FF).contains(letter.value)
            || (0xFB1D...0xFEFC).contains(letter.value)
    }
}
