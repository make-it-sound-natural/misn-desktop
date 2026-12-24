import Cocoa

/// Presses a letter together with ⌘ in the app in front: ⌘C to copy, ⌘V to
/// paste, and ⌘Z to take a paste back.
enum CommandKey {
    /// The app in front goes by the letter. At the place where Z lies on a US
    /// keyboard a French one has W, and ⌘W closes the window.
    static func press(_ letter: String) {
        press(code(for: letter), .maskCommand)
    }

    /// Presses the key at a place of the keyboard.
    static func press(_ keyCode: CGKeyCode, _ flags: CGEventFlags) {
        let source = CGEventSource(stateID: .hidSystemState)
        for isDown in [true, false] {
            let event = CGEvent(
                keyboardEventSource: source, virtualKey: keyCode, keyDown: isDown
            )
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Can be asked on any thread.
    static func code(for letter: String) -> CGKeyCode {
        let find = { CGKeyCode(KeyCodeMapper.keyCode(for: letter) ?? 0) }
        return Thread.isMainThread ? find() : DispatchQueue.main.sync(execute: find)
    }
}
