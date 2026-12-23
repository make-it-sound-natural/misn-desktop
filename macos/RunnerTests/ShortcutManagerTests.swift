import Carbon
import XCTest
@testable import Make_It_Sound_Natural

final class ShortcutManagerTests: XCTestCase, ShortcutManagerDelegate {
    func shortcutManager(_ manager: ShortcutManager, didTriggerHotKeyWithID id: UInt32) {}

    private func check(_ shortcut: String) -> (isValid: Bool, conflict: String?) {
        var answer: (Bool, String?) = (false, nil)
        ShortcutManager(delegate: self).validateShortcut(shortcut) { answer = ($0, $1) }
        return answer
    }

    func testAKeyWithoutACharacterCanBelongToAShortcut() {
        for key in ["f1", "f12", "arrow left", "arrow up", "backspace", "tab"] {
            XCTAssertTrue(check("cmd+shift+\(key)").isValid, key)
        }
        XCTAssertEqual(check("cmd+tab").conflict, "App Switcher")
    }

    func testAnUnknownKeyIsNoShortcut() {
        for key in ["home", "page up", "numpad 1", "f13"] {
            XCTAssertFalse(check("cmd+\(key)").isValid, key)
            XCTAssertEqual(check("cmd+\(key)").conflict, "Invalid format", key)
        }
    }

    func testKeysWithoutACharacterHaveTheirOwnCodes() {
        let codes = [
            "tab": kVK_Tab, "backspace": kVK_Delete,
            "arrow left": kVK_LeftArrow, "arrow right": kVK_RightArrow,
            "arrow up": kVK_UpArrow, "arrow down": kVK_DownArrow,
            "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4,
            "f5": kVK_F5, "f6": kVK_F6, "f7": kVK_F7, "f8": kVK_F8,
            "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12
        ]
        for (name, code) in codes {
            XCTAssertEqual(KeyCodeMapper.keyCode(for: name), UInt32(code), name)
        }
    }
}
