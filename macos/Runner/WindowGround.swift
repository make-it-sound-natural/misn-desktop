import Cocoa

/// Paints what lies behind the page in the colour of the page, so that nothing
/// flashes before the first frame or while the window grows.
final class WindowGround {
    private var observation: NSKeyValueObservation?

    /// `paint` gets the colour for the view of the page, now and whenever the
    /// theme changes.
    init(of window: NSWindow, paint: @escaping (NSColor) -> Void) {
        // A hidden window hears about a new theme only when it comes back.
        observation = NSApplication.shared.observe(
            \.effectiveAppearance,
            options: .initial
        ) { [weak window] app, _ in
            let page = WindowPalette.matching(app.effectiveAppearance).page
            window?.backgroundColor = page
            paint(page)
        }
    }
}

/// The theme that the app had when it ran last.
///
/// The window is there before Flutter can say which theme the user has chosen.
enum LastTheme {
    static let key = "last_theme"

    static func keep(_ theme: String, in defaults: UserDefaults = .standard) {
        defaults.set(theme, forKey: key)
    }

    /// `nil` follows macOS.
    static func appearance(in defaults: UserDefaults = .standard) -> NSAppearance? {
        MethodChannelHandler.appearance(for: defaults.string(forKey: key) ?? "")
    }
}
