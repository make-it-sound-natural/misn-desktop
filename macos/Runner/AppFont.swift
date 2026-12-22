import Cocoa

/// The font of the design for the parts of the app that AppKit draws.
enum AppFont {
    static func of(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: "Rubik",
            .traits: [NSFontDescriptor.TraitKey.weight: weight]
        ])
        guard let font = NSFont(descriptor: descriptor, size: size),
              font.familyName == "Rubik" else {
            return .systemFont(ofSize: size, weight: weight)
        }
        return font
    }
}
