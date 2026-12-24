import XCTest
@testable import Make_It_Sound_Natural

/// Checks that bubble diagnostics record state without exposing error text.
final class StatusBubbleLogTests: XCTestCase {
    private let appLog = TemporaryAppLog()
    private var present: (() -> Void)!

    override func setUpWithError() throws {
        try super.setUpWithError()
        // The panel stays off the screen here.
        present = StatusBubble.shared.present
        StatusBubble.shared.present = {}
        try appLog.install()
    }

    override func tearDown() {
        // The log goes first, so resetting the bubble writes nothing to it.
        appLog.remove()
        let bubble = StatusBubble.shared
        bubble.updateState(.success(.nothing))
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        bubble.hide()
        bubble.present = present
        super.tearDown()
    }

    func testStatesLogTheirCaseAndNoWords() throws {
        let marker = "marker-bubble-words-é"
        let bubble = StatusBubble.shared
        bubble.setupUI()

        bubble.updateState(.success(.text(marker)))
        bubble.updateState(.error(.auth))
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        bubble.hide()

        let log = try appLog.read()
        XCTAssertTrue(log.contains("[StatusBubble] updateState() to: success"))
        XCTAssertTrue(log.contains("[StatusBubble] updateState() to: error (auth)"))
        XCTAssertTrue(log.contains(
            "[StatusBubble] hide() called, currentState: error (auth)"
        ))
        XCTAssertFalse(log.contains(marker))
    }
}
