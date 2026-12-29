import Cocoa

/// The texts of the guides that stand beside System Settings.
extension TextBlock.Style {
    /// What to do now.
    static func sentence(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: 15 * scale, weight: .semibold),
            lineHeight: 21 / 15,
            color: \.ink
        )
    }

    /// The link and what to do about an old copy.
    static func help(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: max(11, 12 * scale), weight: .regular),
            lineHeight: 17 / 12,
            color: \.dim
        )
    }

    /// The same style, smaller where one word of `words` is wider than a line:
    /// it would break apart.
    func fitting(_ words: String, into width: CGFloat) -> Self {
        let widest = words.split(separator: " ")
            .map { CTLine.of(String($0), font: font).width }
            .max() ?? 0
        // Chinese and Japanese have no spaces and break between any two signs.
        guard widest > width, !words.hasSignsWithoutSpaces else { return self }
        let smaller = font.pointSize * width / widest
        return Self(
            font: NSFont(descriptor: font.fontDescriptor, size: (smaller * 2).rounded(.down) / 2)
                ?? font,
            lineHeight: lineHeight,
            color: color
        )
    }
}

private extension String {
    /// Kana or Han, which need no space to break a line.
    var hasSignsWithoutSpaces: Bool {
        unicodeScalars.contains {
            (0x3040...0x30FF).contains($0.value) || $0.properties.isIdeographic
        }
    }
}
