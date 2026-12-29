import Cocoa

/// The colours of the windows. The same values as `AppPalette` in
/// `lib/theme/app_palette.dart`: keep them equal.
struct WindowPalette {
    /// What a button is drawn with.
    struct Fill {
        let ground: NSColor
        let ink: NSColor
    }

    /// The ground of the main window.
    let page: NSColor
    /// The ground of a small window above it.
    let raised: NSColor
    let ink: NSColor
    let dim: NSColor
    /// Hairlines and outlines.
    let line: NSColor
    /// The outline of what can be pulled.
    let edge: NSColor
    /// Words about what went wrong.
    let bad: NSColor
    /// The check mark of what is done. Only AppKit draws it.
    let ok: NSColor
    /// The main button.
    let solid: Fill
    /// The other buttons on the raised ground.
    let soft: Fill
    /// These buttons below the pointer.
    let softOver: Fill

    static func matching(_ appearance: NSAppearance) -> WindowPalette {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }

    static let light = WindowPalette(
        page: .hex(0xFFFFFF),
        raised: .hex(0xFFFFFF),
        ink: .hex(0x1B1D20),
        dim: .hex(0x5F6368),
        line: .hex(0xE4E6E8),
        edge: .hex(0x9AA0A6),
        bad: .hex(0xB71C1C),
        ok: .hex(0x2E7D32),
        solid: Fill(ground: .hex(0x1B1D20), ink: .hex(0xFFFFFF)),
        soft: Fill(ground: .hex(0xF1F3F5), ink: .hex(0x1B1D20)),
        softOver: Fill(ground: .hex(0xE3E6EA), ink: .hex(0x1B1D20))
    )

    static let dark = WindowPalette(
        page: .hex(0x17181B),
        raised: .hex(0x22242A),
        ink: .hex(0xF1F2F4),
        dim: .hex(0xA8ADB4),
        line: .hex(0x32353C),
        edge: .hex(0x757B84),
        bad: .hex(0xFF9D96),
        ok: .hex(0x8FD694),
        solid: Fill(ground: .hex(0xF1F2F4), ink: .hex(0x17181B)),
        soft: Fill(ground: .hex(0x30333B), ink: .hex(0xF1F2F4)),
        softOver: Fill(ground: .hex(0x757B84), ink: .hex(0x17181B))
    )
}
