import Cocoa

/// The colours of the windows. The same values as `AppPalette` in
/// `lib/theme/app_palette.dart`: keep them equal.
struct WindowPalette {
    /// The ground of the main window.
    let page: NSColor
    /// The ground of a small window above it.
    let raised: NSColor
    let ink: NSColor
    let dim: NSColor
    /// The outline of what can be pulled. `AppPalette` has no colour for it: in
    /// the light theme it is darker than the grey there.
    let edge: NSColor
    /// The check mark of what is done. Only AppKit draws it.
    let ok: NSColor

    static func matching(_ appearance: NSAppearance) -> WindowPalette {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }

    static let light = WindowPalette(
        page: .hex(0xFFFFFF),
        raised: .hex(0xFFFFFF),
        ink: .hex(0x1B1D20),
        dim: .hex(0x5F6368),
        edge: .hex(0x9AA0A6),
        ok: .hex(0x2E7D32)
    )

    static let dark = WindowPalette(
        page: .hex(0x17181B),
        raised: .hex(0x22242A),
        ink: .hex(0xF1F2F4),
        dim: .hex(0xA8ADB4),
        edge: .hex(0x757B84),
        ok: .hex(0x8FD694)
    )
}
