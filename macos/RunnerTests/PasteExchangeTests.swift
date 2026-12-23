import Carbon
import XCTest
@testable import Make_It_Sound_Natural

/// ⌘Z and ⌘V for another style. No real key is pressed here.
final class PasteExchangeTests: XCTestCase {
    private var pasteboard: NSPasteboard!
    private var pressed: [String] = []

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        pasteboard.setString("on the clipboard before", forType: .string)
    }

    override func tearDown() {
        ClipboardService.setContent("", pasteboard: pasteboard)
        pasteboard.releaseGlobally()
        pasteboard = nil
        super.tearDown()
    }

    /// Exchanges the text away from the main queue, as the app does.
    private func exchange(keepsClipboard: Bool, isAllowed: Bool = true) -> Bool {
        let exchange = PasteExchange(
            pasteboard: pasteboard,
            press: { [unowned self] key in
                let note = { self.pressed.append("\(key): \(self.clipboard)") }
                Thread.isMainThread ? note() : DispatchQueue.main.sync(execute: note)
            },
            restoreDelay: { _ in 0.02 }
        )
        let hasEnded = expectation(description: "the keys are sent")
        var isDone = false
        DispatchQueue.global().async {
            isDone = exchange.perform(
                "another style", keepsClipboard: keepsClipboard
            ) { isAllowed }
            hasEnded.fulfill()
        }
        wait(for: [hasEnded], timeout: 2)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        return isDone
    }

    private var clipboard: String { pasteboard.string(forType: .string) ?? "" }

    func testTakesBackThePasteAndPutsTheOtherTextThere() {
        XCTAssertTrue(exchange(keepsClipboard: true))

        XCTAssertEqual(
            pressed,
            ["\(kVK_ANSI_Z): another style", "\(kVK_ANSI_V): another style"]
        )
        XCTAssertEqual(clipboard, "on the clipboard before")
    }

    func testTheTextOfTheWindowStaysOnTheClipboard() {
        XCTAssertTrue(exchange(keepsClipboard: false))

        XCTAssertEqual(clipboard, "another style")
    }

    /// Another app has come to the front, or a new run copies its text.
    func testSendsNoKeyThatWouldGoElsewhere() {
        for keepsClipboard in [true, false] {
            XCTAssertFalse(
                exchange(keepsClipboard: keepsClipboard, isAllowed: false)
            )
        }

        XCTAssertTrue(pressed.isEmpty)
        XCTAssertEqual(clipboard, "on the clipboard before")
    }

    func testTheKeysGoToOneAppAtMost() {
        let apps = NSWorkspace.shared.runningApplications

        XCTAssertLessThanOrEqual(apps.filter(TextReplacer.isInFront).count, 1)
    }
}
