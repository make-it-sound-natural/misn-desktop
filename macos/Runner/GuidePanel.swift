import Carbon.HIToolbox
import Cocoa

/// The window of a guide beside System Settings. It comes and goes like the
/// main one.
final class GuidePanel: NSPanel {
    private static let mouse: Set<NSEvent.EventType> = [
        .leftMouseDown, .leftMouseUp, .leftMouseDragged,
        .rightMouseDown, .rightMouseUp, .rightMouseDragged,
        .otherMouseDown, .otherMouseUp, .otherMouseDragged
    ]

    private lazy var fader = WindowFader(window: self)
    private var isHandlingMouse = false

    lazy var deliver: (NSEvent) -> Void = { [weak self] event in
        self?.sendToAppKit(event)
    }

    private func sendToAppKit(_ event: NSEvent) {
        super.sendEvent(event)
    }

    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection {
        .leftToRight
    }

    /// No click or drag gives it the keyboard, and with that no click makes
    /// the app active: what is typed for System Settings, such as a password,
    /// must not come here. `becomesKeyOnlyIfNeeded` is not enough, as macOS
    /// also makes a window key for a click on its title bar. The keys of macOS
    /// and VoiceOver ask while no mouse event is handled, and get it.
    override var canBecomeKey: Bool { !isHandlingMouse && super.canBecomeKey }

    /// Cancel, as with Command-period, closes it.
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    /// While it has the keyboard, Escape closes it, whatever has the focus. Not
    /// every macOS turns the key into `cancelOperation`, so the window takes it
    /// itself.
    override func sendEvent(_ event: NSEvent) {
        if Self.mouse.contains(event.type) {
            // A click can run a loop of its own, which brings more of them.
            let wasHandlingMouse = isHandlingMouse
            isHandlingMouse = true
            defer { isHandlingMouse = wasHandlingMouse }
            return deliver(event)
        }
        guard event.type == .keyDown, event.keyCode == kVK_Escape else {
            return deliver(event)
        }
        if event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) {
            close()
        }
    }

    /// It gets the keyboard without a click, by the keys of macOS or VoiceOver.
    /// The link has the focus then and shows it, and Return presses it: Tab
    /// does not lead there from the window itself.
    override func becomeKey() {
        super.becomeKey()
        focusInitialResponder()
    }

    private func focusInitialResponder() {
        if firstResponder === self,
           let start = initialFirstResponder,
           !start.isHiddenOrHasHiddenAncestor {
            makeFirstResponder(start)
        }
        (firstResponder as? GuideLink)?.showRing()
    }

    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        fader.order(place) { super.order(place, relativeTo: otherWin) }
    }
}
