import Carbon

/// The keys ⌥1 to ⌥4. They are registered only while the bubble shows the
/// styles, because in every other moment they type a character.
extension ShortcutManager {

    func enableStyleKeys(for tones: [StyleTone]) {
        guard styleKeyRefs.isEmpty else { return }
        for tone in tones {
            var ref: EventHotKeyRef?
            registerHotKey("alt+\(tone.digit)", id: tone.shortcutID, ref: &ref)
            // A key that the user has as an own shortcut keeps its meaning.
            if let ref { styleKeyRefs.append(ref) }
        }
    }

    func disableStyleKeys() {
        styleKeyRefs.forEach { UnregisterEventHotKey($0) }
        styleKeyRefs = []
    }
}

extension StyleTone {
    private static let firstShortcutID: UInt32 = 11

    /// Its id among the global shortcuts, next to `ShortcutID`.
    var shortcutID: UInt32 { Self.firstShortcutID + UInt32(digit - 1) }

    init?(shortcutID: UInt32) {
        guard let tone = Self.allCases.first(where: { $0.shortcutID == shortcutID }) else {
            return nil
        }
        self = tone
    }
}
