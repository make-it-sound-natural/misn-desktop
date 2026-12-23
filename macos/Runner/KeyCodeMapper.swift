import Carbon

/// Maps keyboard key strings to their corresponding virtual key codes
struct KeyCodeMapper {
    /// The keys by their places on a US keyboard. `ShortcutFormatter.keyNames`
    /// in Dart is the same list.
    private static let keyCodeMap: [String: UInt32] = [
        "a": UInt32(kVK_ANSI_A),
        "b": UInt32(kVK_ANSI_B),
        "c": UInt32(kVK_ANSI_C),
        "d": UInt32(kVK_ANSI_D),
        "e": UInt32(kVK_ANSI_E),
        "f": UInt32(kVK_ANSI_F),
        "g": UInt32(kVK_ANSI_G),
        "h": UInt32(kVK_ANSI_H),
        "i": UInt32(kVK_ANSI_I),
        "j": UInt32(kVK_ANSI_J),
        "k": UInt32(kVK_ANSI_K),
        "l": UInt32(kVK_ANSI_L),
        "m": UInt32(kVK_ANSI_M),
        "n": UInt32(kVK_ANSI_N),
        "o": UInt32(kVK_ANSI_O),
        "p": UInt32(kVK_ANSI_P),
        "q": UInt32(kVK_ANSI_Q),
        "r": UInt32(kVK_ANSI_R),
        "s": UInt32(kVK_ANSI_S),
        "t": UInt32(kVK_ANSI_T),
        "u": UInt32(kVK_ANSI_U),
        "v": UInt32(kVK_ANSI_V),
        "w": UInt32(kVK_ANSI_W),
        "x": UInt32(kVK_ANSI_X),
        "y": UInt32(kVK_ANSI_Y),
        "z": UInt32(kVK_ANSI_Z),
        "0": UInt32(kVK_ANSI_0),
        "1": UInt32(kVK_ANSI_1),
        "2": UInt32(kVK_ANSI_2),
        "3": UInt32(kVK_ANSI_3),
        "4": UInt32(kVK_ANSI_4),
        "5": UInt32(kVK_ANSI_5),
        "6": UInt32(kVK_ANSI_6),
        "7": UInt32(kVK_ANSI_7),
        "8": UInt32(kVK_ANSI_8),
        "9": UInt32(kVK_ANSI_9),
        "space": UInt32(kVK_Space),
        "enter": UInt32(kVK_Return),
        "return": UInt32(kVK_Return),
        "esc": UInt32(kVK_Escape),
        "escape": UInt32(kVK_Escape),
        "tab": UInt32(kVK_Tab),
        "backspace": UInt32(kVK_Delete),
        "arrow left": UInt32(kVK_LeftArrow),
        "arrow right": UInt32(kVK_RightArrow),
        "arrow up": UInt32(kVK_UpArrow),
        "arrow down": UInt32(kVK_DownArrow),
        "f1": UInt32(kVK_F1),
        "f2": UInt32(kVK_F2),
        "f3": UInt32(kVK_F3),
        "f4": UInt32(kVK_F4),
        "f5": UInt32(kVK_F5),
        "f6": UInt32(kVK_F6),
        "f7": UInt32(kVK_F7),
        "f8": UInt32(kVK_F8),
        "f9": UInt32(kVK_F9),
        "f10": UInt32(kVK_F10),
        "f11": UInt32(kVK_F11),
        "f12": UInt32(kVK_F12),
        "`": UInt32(kVK_ANSI_Grave),
        "~": UInt32(kVK_ANSI_Grave),
        "-": UInt32(kVK_ANSI_Minus),
        "=": UInt32(kVK_ANSI_Equal),
        "[": UInt32(kVK_ANSI_LeftBracket),
        "]": UInt32(kVK_ANSI_RightBracket),
        "\\": UInt32(kVK_ANSI_Backslash),
        ";": UInt32(kVK_ANSI_Semicolon),
        "'": UInt32(kVK_ANSI_Quote),
        ",": UInt32(kVK_ANSI_Comma),
        ".": UInt32(kVK_ANSI_Period),
        "/": UInt32(kVK_ANSI_Slash)
    ]

    /// Returns the virtual key code for a given key string
    /// - Parameters:
    ///   - key: The key string (e.g., "a", "space", "enter")
    ///   - layout: Tells where a letter lies. Without it, or when no key types
    ///     the letter, its place on a US keyboard counts.
    /// - Returns: The corresponding virtual key code, or nil if not found
    static func keyCode(
        for key: String,
        in layout: KeyboardLayout? = .current
    ) -> UInt32? {
        guard let place = keyCodeMap[key] else { return nil }
        guard let letter = letter(key) else { return place }
        return layout?.keyCode(for: letter) ?? place
    }

    /// The name of every key that a shortcut can have, by its code. The app
    /// saves a shortcut with this name, and `keyCode(for:in:)` finds the same
    /// key again. So nobody else may give a name to a key that is pressed.
    static func names(in layout: KeyboardLayout? = .current) -> [UInt32: String] {
        var names: [UInt32: String] = [:]
        for (name, place) in keyCodeMap where !otherWords.contains(name) {
            names[place] = name
        }
        // A letter takes the key that types it, whatever lies there in the US.
        for (name, place) in keyCodeMap {
            guard let letter = letter(name),
                  let key = layout?.keyCode(for: letter), key != place
            else { continue }
            if names[place] == name { names[place] = nil }
            names[key] = name
        }
        return names
    }

    /// Words for keys that have a name already. An older version can have saved
    /// a shortcut with them.
    private static let otherWords: Set<String> = ["return", "esc", "escape", "~"]

    private static func letter(_ name: String) -> Character? {
        guard name.count == 1, let letter = name.first, letter.isLetter else { return nil }
        return letter
    }
}
