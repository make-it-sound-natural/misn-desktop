import XCTest
@testable import Make_It_Sound_Natural

/// Checks that bubble diagnostics record state without exposing error text.
final class StatusBubbleLogTests: XCTestCase {
    private let suiteName = "StatusBubbleLogTests.\(UUID().uuidString)"
    private let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let queue = DispatchQueue(label: "StatusBubbleLogTests")
    private var logWriteFailed = false

    override func setUpWithError() throws {
        try super.setUpWithError()
        let settings = DiagnosticsSettings(
            defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)),
            environment: [:],
            isDebugBuild: false,
            rootDirectory: rootDirectory
        )
        try settings.setEnabled(true)
        AppLog.sharedSink = LogFileSink(
            settings: settings,
            queue: queue,
            reportFailure: { [weak self] _ in self?.logWriteFailed = true }
        )
    }

    override func tearDown() {
        AppLog.sharedSink = nil
        let bubble = StatusBubble.shared
        bubble.updateState(.success)
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        bubble.hide()

        queue.sync {}
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: rootDirectory)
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

        queue.sync {}
        XCTAssertFalse(logWriteFailed)
        let logFile = rootDirectory.appendingPathComponent(LogFileSink.fileName)
        let log = try String(contentsOf: logFile, encoding: .utf8)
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
