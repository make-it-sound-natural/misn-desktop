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

    // MARK: - The names of the keys

    /// The recorder saves the name of the key that is pressed. If it led to
    /// another key, the shortcut would never answer to the one that was recorded.
    func testANameLeadsToItsKeyOnEveryKeyboard() throws {
        let sources = try XCTUnwrap(
            TISCreateInputSourceList(nil, true).takeRetainedValue() as? [TISInputSource]
        )
        let layouts = sources.compactMap(KeyboardLayout.init)
        XCTAssertGreaterThan(layouts.count, 100)

        for layout in layouts {
            for (code, name) in KeyCodeMapper.names(in: layout) {
                XCTAssertEqual(KeyCodeMapper.keyCode(for: name, in: layout), code, name)
            }
        }
    }

    func testAKeyIsCalledByItsLetterOrByItsPlaceInTheUS() throws {
        let french = KeyCodeMapper.names(in: try layout("French"))

        XCTAssertEqual(french[12], "a")
        XCTAssertEqual(french[41], "m")
        XCTAssertEqual(french[18], "1")
        // The comma lies where M is in the US, and M lies elsewhere.
        XCTAssertNil(french[46])
        XCTAssertEqual(french[43], ",")
    }

    /// The keys type other letters there without ⌘ or with ⇧.
    func testAKeyIsCalledByTheLetterThatItTypesWithCommand() throws {
        XCTAssertEqual(KeyCodeMapper.names(in: try layout("DVORAK-QWERTYCMD"))[1], "s")

        let turkish = KeyCodeMapper.names(in: try layout("Turkish-QWERTY-PC"))
        XCTAssertEqual(turkish[39], "i")
        XCTAssertNil(turkish[34])
    }

    func testEveryKeyHasOneNameWithoutALayout() {
        let names = KeyCodeMapper.names(in: nil)

        XCTAssertEqual(names.count, Set(names.values).count)
        XCTAssertEqual(names[36], "enter")
        XCTAssertEqual(names[50], "`")
        XCTAssertNil(names[53], "Escape closes the recorder")
    }

    // MARK: - A change of the keyboard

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
