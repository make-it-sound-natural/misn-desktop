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

    private func codes(_ letters: String, in name: String) throws -> [Int] {
        let layout = try layout(name)
        return letters.map { Int(CommandKey.code(for: $0, in: layout)) }
    }

    /// ⌘C, ⌘V, and ⌘Z. The first two lie at one place in most of the world.
    func testFindsTheLettersOfCopyPasteAndUndo() throws {
        XCTAssertEqual(try codes("cvz", in: "US"), [8, 9, 6])
        XCTAssertEqual(try codes("cvz", in: "German"), [8, 9, 16])
        XCTAssertEqual(try codes("cvz", in: "French"), [8, 9, 13])
        XCTAssertEqual(try codes("cvz", in: "Dvorak"), [34, 47, 44])
    }

    /// Here a letter depends on ⌘: without it these keys type other ones.
    func testAsksForTheLetterThatIsTypedWithCommand() throws {
        XCTAssertEqual(try codes("cvz", in: "Russian"), [8, 9, 6])
        XCTAssertEqual(try codes("cvz", in: "DVORAK-QWERTYCMD"), [8, 9, 6])
        XCTAssertNil(try layout("Russian").keyCode(typing: "z"))
        XCTAssertEqual(try layout("DVORAK-QWERTYCMD").keyCode(typing: "c"), 34)
    }

    func testTakesTheUSPlaceWhenNoLayoutIsKnown() {
        XCTAssertEqual("cvz".map { CommandKey.code(for: $0, in: nil) }, [8, 9, 6])
    }

    /// macOS stops an app that asks for the layout on another thread.
    func testCanBeAskedFromAnyThread() {
        let isAnswered = expectation(description: "answered")
        DispatchQueue.global().async {
            _ = CommandKey.code(for: "v")
            isAnswered.fulfill()
        }
        wait(for: [isAnswered], timeout: 5)
    }
}
