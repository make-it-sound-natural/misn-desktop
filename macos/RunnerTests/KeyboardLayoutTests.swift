import Carbon
import XCTest
@testable import Make_It_Sound_Natural

/// Where the letters lie on the keyboards of the world. Nothing is pressed,
/// and the keyboard of this Mac stays as it is.
final class KeyboardLayoutTests: XCTestCase {
    private func layout(_ name: String) throws -> KeyboardLayout {
        let wanted = [
            kTISPropertyInputSourceID as String: "com.apple.keylayout.\(name)"
        ]
        let found = TISCreateInputSourceList(wanted as CFDictionary, true)
            .takeRetainedValue() as? [TISInputSource]
        return try XCTUnwrap(KeyboardLayout(XCTUnwrap(found?.first)))
    }

    private func codes(_ keys: [String], in name: String) throws -> [UInt32?] {
        let layout = try layout(name)
        return keys.map { KeyCodeMapper.keyCode(for: $0, in: layout) }
    }

    /// ⌘C and ⌘V lie at one place in most of the world, ⌘Z does not.
    func testFindsTheLettersOfCopyPasteAndUndo() throws {
        XCTAssertEqual(try codes(["c", "v", "z"], in: "US"), [8, 9, 6])
        XCTAssertEqual(try codes(["c", "v", "z"], in: "German"), [8, 9, 16])
        XCTAssertEqual(try codes(["c", "v", "z"], in: "French"), [8, 9, 13])
        XCTAssertEqual(try codes(["c", "v", "z"], in: "Dvorak"), [34, 47, 44])
    }

    /// Without ⌘ these keys type other letters.
    func testAsksForTheLetterThatIsTypedWithCommand() throws {
        XCTAssertEqual(try codes(["c", "v", "z"], in: "Russian"), [8, 9, 6])
        XCTAssertEqual(try codes(["c", "v", "z"], in: "DVORAK-QWERTYCMD"), [8, 9, 6])
    }

    func testFindsAnyOtherKeyByItsPlace() throws {
        let keys = ["1", "-", "[", ";", "space", "enter"]

        for name in ["German", "French", "Dvorak", "Russian"] {
            XCTAssertEqual(try codes(keys, in: name), try codes(keys, in: "US"), name)
        }
    }

    func testTakesTheUSPlaceWhenNoLayoutIsKnown() {
        XCTAssertEqual(
            ["c", "v", "z"].map { KeyCodeMapper.keyCode(for: $0, in: nil) }, [8, 9, 6]
        )
        XCTAssertNil(KeyCodeMapper.keyCode(for: "ß", in: nil))
    }

    /// macOS stops an app that asks for the layout on another thread.
    func testTheKeyOfALetterCanBeAskedFromAnyThread() {
        let isAnswered = expectation(description: "answered")
        DispatchQueue.global().async {
            _ = CommandKey.code(for: "v")
            isAnswered.fulfill()
        }
        wait(for: [isAnswered], timeout: 5)
    }

    func testOnlyAKeyboardWithOtherPlacesIsAChange() throws {
        var now = try layout("US")
        var changes = 0
        let observer = KeyboardLayoutObserver(current: { now }, onChange: { changes += 1 })

        now = try layout("Russian")
        observer.look()
        XCTAssertEqual(changes, 0)

        now = try layout("German")
        observer.look()
        observer.look()
        XCTAssertEqual(changes, 1)
    }
}
