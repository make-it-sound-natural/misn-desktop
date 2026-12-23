import Cocoa

/// The colours of the bubble. The same values as `AppPalette` in
/// `lib/theme/app_palette.dart`: keep them equal.
struct BubblePalette {
    /// One colour with everything that is drawn in it.
    struct Hue {
        /// Text on the bubble.
        let ink: NSColor
        /// Fill of a key.
        let solid: NSColor
        /// Text on the fill.
        let onSolid: NSColor
        /// The mark after a success.
        let line: NSColor
    }

    /// The soft shadow that lifts the bubble off the other app.
    struct Shadow {
        let color: NSColor
        let opacity: Float
        /// The softness of its edge.
        let radius: CGFloat
        /// How far it lies below the bubble.
        let drop: CGFloat
    }

    let ground: NSColor
    let ink: NSColor
    let dim: NSColor
    /// The mark of a stopped run.
    let stopped: NSColor
    /// The six arcs of the ring, clockwise from the right.
    let ring: [NSColor]
    /// The hairline around the bubble.
    let rim: NSColor
    let shadow: Shadow
    private let hues: [StyleTone: Hue]

    /// The mark of a failed run is red like the ring.
    var failed: NSColor { ring[0] }

    func hue(_ tone: StyleTone) -> Hue {
        hues[tone] ?? Hue(ink: ink, solid: ink, onSolid: ground, line: ink)
    }

    static func matching(_ appearance: NSAppearance) -> BubblePalette {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }

    static let light = BubblePalette(
        ground: .hex(0xFFFFFF),
        ink: .hex(0x1B1D20),
        dim: .hex(0x5F6368),
        stopped: .hex(0x878C92),
        ring: [0xE53935, 0xFB8C00, 0x43A047, 0x1E88E5, 0x8E24AA, 0xD81B60].map(NSColor.hex),
        rim: .hex(0x14181E).withAlphaComponent(0.16),
        shadow: Shadow(color: .hex(0x14181E), opacity: 0.22, radius: 22, drop: 14),
        hues: [
            .balanced: Hue(0x0B5CA8, solid: 0x1565C0, onSolid: 0xFFFFFF, line: 0x1565C0),
            .casual: Hue(0x8A4600, solid: 0xFB8C00, onSolid: 0x2B1600, line: 0xFB8C00),
            .formal: Hue(0x6F1A87, solid: 0x8E24AA, onSolid: 0xFFFFFF, line: 0x8E24AA),
            .concise: Hue(0x1C6322, solid: 0x2E7D32, onSolid: 0xFFFFFF, line: 0x2E7D32)
        ]
    )

    static let dark = BubblePalette(
        ground: .hex(0x22242A),
        ink: .hex(0xF1F2F4),
        dim: .hex(0xA8ADB4),
        stopped: .hex(0x90959D),
        ring: [0xEF5350, 0xFFA726, 0x66BB6A, 0x42A5F5, 0xBA68C8, 0xEC407A].map(NSColor.hex),
        rim: .hex(0xFFFFFF).withAlphaComponent(0.14),
        shadow: Shadow(color: .hex(0x000000), opacity: 0.55, radius: 24, drop: 16),
        hues: [
            .balanced: Hue(0x8CC8FF, solid: 0x1E6FC4, onSolid: 0xFFFFFF, line: 0x42A5F5),
            .casual: Hue(0xFFC27A, solid: 0xD97706, onSolid: 0x1C0E00, line: 0xFFA726),
            .formal: Hue(0xE6B0F4, solid: 0x9A35B5, onSolid: 0xFFFFFF, line: 0xC86FDB),
            .concise: Hue(0x9ADB9E, solid: 0x2E7D32, onSolid: 0xFFFFFF, line: 0x66BB6A)
        ]
    )
}

private extension BubblePalette.Hue {
    init(_ ink: Int, solid: Int, onSolid: Int, line: Int) {
        self.init(
            ink: .hex(ink),
            solid: .hex(solid),
            onSolid: .hex(onSolid),
            line: .hex(line)
        )
    }
}

extension NSColor {
    /// An opaque sRGB colour, written like in the design: `0x1565C0`.
    static func hex(_ value: Int) -> NSColor {
        func part(_ shift: Int) -> CGFloat { CGFloat(value >> shift & 0xFF) / 255 }
        return NSColor(srgbRed: part(16), green: part(8), blue: part(0), alpha: 1)
    }

    /// This colour on its way to another one, both in sRGB.
    func mixed(with other: NSColor, _ share: Double) -> NSColor {
        guard share > 0,
              let from = usingColorSpace(.sRGB),
              let end = other.usingColorSpace(.sRGB) else { return self }
        func part(_ start: CGFloat, _ stop: CGFloat) -> CGFloat {
            start + (stop - start) * CGFloat(share)
        }
        return NSColor(
            srgbRed: part(from.redComponent, end.redComponent),
            green: part(from.greenComponent, end.greenComponent),
            blue: part(from.blueComponent, end.blueComponent),
            alpha: part(from.alphaComponent, end.alphaComponent)
        )
    }
}
