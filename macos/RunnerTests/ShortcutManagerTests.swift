import Carbon
import XCTest
@testable import Make_It_Sound_Natural

final class ShortcutManagerTests: XCTestCase, ShortcutManagerDelegate {
    func shortcutManager(_ manager: ShortcutManager, didTriggerHotKeyWithID id: UInt32) {}

    private func check(_ shortcut: String) -> (isValid: Bool, owner: ShortcutOwner?) {
        var answer: (Bool, ShortcutOwner?) = (false, nil)
        ShortcutManager(delegate: self).validateShortcut(shortcut) { answer = ($0, $1) }
        return answer
    }

    func testAKeyWithoutACharacterCanBelongToAShortcut() {
        for key in ["f1", "f12", "arrow left", "arrow up", "backspace", "tab"] {
            XCTAssertTrue(check("cmd+shift+\(key)").isValid, key)
        }
        XCTAssertEqual(check("cmd+tab").owner, .appSwitcher)
    }

    func testAnUnknownKeyIsNoShortcut() {
        for key in ["home", "page up", "numpad 1", "f13"] {
            XCTAssertFalse(check("cmd+\(key)").isValid, key)
            XCTAssertNil(check("cmd+\(key)").owner, key)
        }
    }

    /// Flutter knows the owners by these names.
    func testTellsDartWhatHasTheKeysAlready() {
        let dart = DartSideStub()
        let handler = MethodChannelHandler.forTests(dart: dart)
        let manager = ShortcutManager(delegate: self)
        handler.onValidateShortcut = { manager.validateShortcut($0, completion: $1) }
        let owners = [
            "cmd+c": "copy", "cmd+v": "paste", "cmd+x": "cut", "cmd+z": "undo",
            "cmd+a": "selectAll", "cmd+q": "quit", "cmd+w": "closeWindow",
            "cmd+space": "spotlight", "cmd+tab": "appSwitcher",
            "cmd+shift+4": "screenshots"
        ]
        func answer(to shortcut: String) -> [String: Any]? {
            var answer: [String: Any]?
            dart.call("validateShortcut", shortcut) { answer = $0 as? [String: Any] }
            return answer
        }

        for (shortcut, owner) in owners {
            XCTAssertEqual(answer(to: shortcut)?["isValid"] as? Bool, false, shortcut)
            XCTAssertEqual(answer(to: shortcut)?["takenBy"] as? String, owner, shortcut)
        }
        XCTAssertEqual(answer(to: "cmd+shift+f12")?["isValid"] as? Bool, true)
        XCTAssertTrue(answer(to: "cmd+f13")?["takenBy"] is NSNull)
        XCTAssertEqual(
            ShortcutOwner.allCases.prefix(3).map(\.rawValue),
            ["correction", "replaceContext", "appendContext"]
        )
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
