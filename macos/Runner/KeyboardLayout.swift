import Carbon
import Foundation

/// Tells which key types a letter.
///
/// A key code is a place on the keyboard, and the letters lie elsewhere on a
/// French or a German one. Ask only on the main thread, macOS insists on it.
struct KeyboardLayout {
    private let data: Data

    /// The layout that the user types with at the moment.
    static var current: KeyboardLayout? {
        guard let source = TISCopyCurrentKeyboardLayoutInputSource() else { return nil }
        return KeyboardLayout(source.takeRetainedValue())
    }

    init?(_ source: TISInputSource) {
        guard let layout = TISGetInputSourceProperty(
            source, kTISPropertyUnicodeKeyLayoutData
        ) else { return nil }
        data = Unmanaged<CFData>.fromOpaque(layout).takeUnretainedValue() as Data
    }

    /// - Parameter modifiers: What is held down, for example `cmdKey`. Some
    ///   layouts type other letters then.
    /// - Returns: nil when no key types the letter, as in a Russian layout.
    func keyCode(typing letter: Character, with modifiers: Int = 0) -> UInt32? {
        (UInt32(0)...50).first { character(of: $0, with: modifiers) == letter }
    }

    private func character(of keyCode: UInt32, with modifiers: Int) -> Character? {
        data.withUnsafeBytes { bytes in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress
            else { return nil }
            var deadKeyState: UInt32 = 0
            var length = 0
            var characters = [UniChar](repeating: 0, count: 4)
            let status = UCKeyTranslate(
                layout,
                UInt16(keyCode),
                UInt16(kUCKeyActionDown),
                UInt32(modifiers >> 8) & 0xFF,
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
}
