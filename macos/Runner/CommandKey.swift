import Carbon
import Cocoa

/// Presses a letter together with ⌘ in the app in front: ⌘C to copy, ⌘V to
/// paste, and ⌘Z to take a paste back.
enum CommandKey {
    /// The app in front goes by the letter. At the place where Z lies on a US
    /// keyboard a French one has W, and ⌘W closes the window.
    static func press(_ letter: Character) {
        press(code(for: letter), .maskCommand)
    }

    /// Presses a key at a place of the keyboard.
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

    /// The key that types a letter while ⌘ is held down, or its place on a US
    /// keyboard when no key does.
    static func code(
        for letter: Character,
        in layout: @escaping @autoclosure () -> KeyboardLayout? = .current
    ) -> CGKeyCode {
        let find = { layout()?.keyCode(typing: letter, with: cmdKey) }
        let code = Thread.isMainThread
            ? find()
            : DispatchQueue.main.sync(execute: find)
        return CGKeyCode(code ?? KeyCodeMapper.keyCode(for: String(letter)) ?? 0)
    }
}
