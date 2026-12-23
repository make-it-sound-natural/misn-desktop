import Carbon
import Foundation

/// Tells where the letters lie on the keyboard while ⌘ is held down.
///
/// A key code is a place, and the letters lie elsewhere on a French or a German
/// keyboard. Ask only on the main thread, macOS insists on it.
struct KeyboardLayout: Equatable {
    private var places: [Character: UInt32] = [:]

    /// The layout that the user types with at the moment.
    static var current: KeyboardLayout? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource() else { return nil }
        return KeyboardLayout(source.takeRetainedValue())
    }

    init?(_ source: TISInputSource) {
        guard let property = TISGetInputSourceProperty(
            source, kTISPropertyUnicodeKeyLayoutData
        ) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress
            else { return }
            // From the end, so that the first of two keys with one letter counts.
            for keyCode in (UInt32(0)...50).reversed() {
                guard let letter = Self.letter(of: keyCode, in: layout) else { continue }
                places[letter] = keyCode
            }
        }
    }

    /// - Returns: The code of the key that types the letter, or nil when no key
    ///   does.
    func keyCode(for letter: Character) -> UInt32? {
        places[letter]
    }

    /// Some layouts type Latin letters only together with ⌘, as the Russian one
    /// does, or have them in other places then.
    private static func letter(
        of keyCode: UInt32,
        in layout: UnsafePointer<UCKeyboardLayout>
    ) -> Character? {
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = UCKeyTranslate(
            layout,
            UInt16(keyCode),
            UInt16(kUCKeyActionDown),
            UInt32(cmdKey >> 8) & 0xFF,
            UInt32(LMGetKbdType()),
            OptionBits(kUCKeyTranslateNoDeadKeysMask),
            &deadKeyState,
            characters.count,
            &length,
            &characters
        )
        guard status == noErr, length == 1 else { return nil }
        return String(utf16CodeUnits: characters, count: length).first
    }
}

/// Tells when the user takes a keyboard on which the letters lie elsewhere.
final class KeyboardLayoutObserver: NSObject {
    private let current: () -> KeyboardLayout?
    private let onChange: () -> Void
    private var layout: KeyboardLayout?

    init(
        current: @escaping () -> KeyboardLayout? = { .current },
        onChange: @escaping () -> Void
    ) {
        self.current = current
        self.onChange = onChange
        layout = current()
        super.init()
        // An app in the background would hear of it only when it comes to the
        // front again.
        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(look),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            suspensionBehavior: .deliverImmediately
        )
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
    }

    /// From English to Russian and back nothing changes for shortcuts.
    @objc func look() {
        let now = current()
        guard now != layout else { return }
        layout = now
        onChange()
    }
}
