import Carbon.HIToolbox
import Cocoa

/// The window of a guide beside System Settings. It comes and goes like the
/// main one.
final class GuidePanel: NSPanel {
    private lazy var fader = WindowFader(window: self)

    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection {
        .leftToRight
    }

    /// Cancel, as with Command-period, closes it.
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    /// While it has the keyboard, Escape closes it, whatever has the focus. Not
    /// every macOS turns the key into `cancelOperation`, so the window takes it
    /// itself.
    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown, event.keyCode == kVK_Escape else {
            return super.sendEvent(event)
        }
        if event.modifierFlags.isDisjoint(with: [.command, .option, .control, .shift]) {
            close()
        }
    }

    /// It gets the keyboard without a click, by the keys of macOS or VoiceOver.
    /// The link has the focus then, which Return presses: Tab does not lead
    /// there from the window itself.
    override func becomeKey() {
        super.becomeKey()
        guard firstResponder === self,
              let start = initialFirstResponder,
              !start.isHiddenOrHasHiddenAncestor
        else { return }
        makeFirstResponder(start)
    }

    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        fader.order(place) { super.order(place, relativeTo: otherWin) }
    }
}
