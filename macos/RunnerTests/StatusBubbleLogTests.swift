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
        bubble.updateState(.success)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        bubble.hide()
        bubble.present = present
        super.tearDown()
    }

    func testErrorStateLogsItsCaseAndNoMessage() throws {
        let marker = "marker-bubble-error-é"
        let bubble = StatusBubble.shared
        bubble.setupUI()

        bubble.updateState(.error(message: marker))
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        bubble.showError(message: marker)
        bubble.hide()

        let log = try appLog.read()
        XCTAssertTrue(log.contains("[StatusBubble] updateState() to: error"))
        XCTAssertTrue(log.contains(
            "[StatusBubble] showError(), message length: \(marker.count)"
        ))
        XCTAssertTrue(log.contains(
            "[StatusBubble] hide() called, currentState: error"
        ))
        XCTAssertFalse(log.contains(marker))
    }
}
