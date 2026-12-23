import Cocoa

/// A title bar that belongs to the page: it has no ground and no text, and its
/// three buttons stand on one line with the header of the page.
enum WindowTitleBar {
    static func clear(_ window: NSWindow) {
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        guard #available(macOS 11.0, *) else { return }
        // AppKit centres the buttons in the bar, and an empty toolbar makes the
        // bar higher. Buttons that are moved by hand jump back whenever the
        // window changes its size, its theme, or fills the screen.
        window.toolbar = NSToolbar(identifier: "Empty")
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
    }
}

/// Keeps macOS from moving the window by the controls in the header.
///
/// The clear title bar lies over the header of the page. Whoever presses the
/// mouse there and pulls moves the window, even on a button or in a text field:
/// macOS leaves out only the views that can be in use and handle the mouse
/// themselves, and does not see that Flutter does. This view says so for the
/// whole page and lets every click through. Where the page is empty,
/// `WindowDragArea` in Dart moves the window.
final class WindowDragShield: NSView {
    static func cover(_ page: NSView) {
        let shield = WindowDragShield(frame: page.bounds)
        shield.autoresizingMask = [.width, .height]
        page.addSubview(shield)
    }

    // macOS asks for these three.
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) {}

    override var canBecomeKeyView: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
