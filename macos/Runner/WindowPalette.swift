import Cocoa

/// The colours of the window. The same values as `AppPalette` in
/// `lib/theme/app_palette.dart`: keep them equal.
struct WindowPalette {
    /// The ground of the window.
    let page: NSColor

    static func matching(_ appearance: NSAppearance) -> WindowPalette {
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
    }

    static let light = WindowPalette(page: .hex(0xFFFFFF))
    static let dark = WindowPalette(page: .hex(0x17181B))
}
