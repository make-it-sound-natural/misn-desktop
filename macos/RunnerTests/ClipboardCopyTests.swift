import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// A ⌘C that still waits for its answer while the next thing happens. The user
/// presses the shortcut twice, or a paste puts back the clipboard.
final class ClipboardCopyTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard.withUniqueName()
    }

    override func tearDown() {
        ClipboardService.setContent("", pasteboard: pasteboard)
        pasteboard.releaseGlobally()
        pasteboard = nil
        super.tearDown()
    }

    /// Both presses of a double press are answered at last, but only the second
    /// brings the text. The first one had put back the clipboard, and the
    /// second then took the old clipboard for the selected text.
    func testASecondCopyTakesThePlaceOfOneThatWaits() {
        write("on the clipboard before")
        let second = expectation(description: "the second copy has ended")
        var captured: [String] = []

        copy { captured.append("first: \($0 ?? "nothing")") }
        copy {
            captured.append("second: \($0 ?? "nothing")")
            second.fulfill()
        }
        after(0.03) { self.write("selected text") }
        wait(for: [second], timeout: 2)
        pass(0.1)

        XCTAssertEqual(captured, ["second: selected text"])
        XCTAssertEqual(
            pasteboard.string(forType: .string), "on the clipboard before"
        )
    }

    func testBothAnswersOfABusyAppAreAwaited() {
        write("on the clipboard before")
        let second = expectation(description: "the second copy has ended")
        var captured: String?

        // Looks so seldom that the second press comes before.
        copy(every: 200) { _ in XCTFail("the first copy is outdated") }
        after(0.02) {
            self.write("selected text")
            // Looks at 0.12 and at 0.22. The other answer comes in between.
            self.copy(every: 100) {
                captured = $0
                second.fulfill()
            }
        }
        after(0.17) { self.write("selected text") }
        wait(for: [second], timeout: 2)
        pass(0.3)

        XCTAssertEqual(captured, "selected text")
        XCTAssertEqual(
            pasteboard.string(forType: .string), "on the clipboard before"
        )
    }

    func testWhatThisAppWritesIsNoAnswer() {
        write("on the clipboard before")
        let paste = ClipboardService.snapshotAndSetTransientContent(
            "first rewrite", pasteboard: pasteboard
        )

        let hasEnded = expectation(description: "the copy has ended")
        var captured: String?

        copy {
            captured = $0
            hasEnded.fulfill()
        }
        after(0.02) {
            XCTAssertTrue(ClipboardService.restore(
                paste.snapshot,
                expectedChangeCount: paste.changeCount,
                pasteboard: self.pasteboard
            ))
        }
        after(0.05) { self.write("second selection") }
        wait(for: [hasEnded], timeout: 2)

        XCTAssertEqual(captured, "second selection")
        XCTAssertEqual(
            pasteboard.string(forType: .string), "on the clipboard before"
        )
    }

    /// Presses ⌘C and looks for the answer every few milliseconds. It gives up
    /// so late that a busy computer does not matter.
    private func copy(
        every milliseconds: useconds_t = 10,
        completion: @escaping (String?) -> Void
    ) {
        ClipboardService.captureSelectedText(
            timeout: 100,
            pollIntervalMicroseconds: milliseconds * 1_000,
            pasteboard: pasteboard,
            simulateKeyPress: {},
            completion: completion
        )
    }

    private func write(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func after(_ seconds: TimeInterval, _ action: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: action)
    }

    private func pass(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }
}
