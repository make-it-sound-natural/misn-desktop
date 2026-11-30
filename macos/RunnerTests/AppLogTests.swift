import XCTest
@testable import Make_It_Sound_Natural

/// Exercises the logger's file routing and lazy debug messages.
final class AppLogTests: XCTestCase {
    private let suiteName = "AppLogTests.\(UUID().uuidString)"
    private let fileManager = FileManager.default
    private let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let queue = DispatchQueue(label: "AppLogTests")

    override func tearDown() {
        AppLog.sharedSink = nil
        queue.sync {}
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? fileManager.removeItem(at: rootDirectory)
        super.tearDown()
    }

    func testSwitchOffWritesNothing() throws {
        let sink = try makeSink(enabled: false)
        let logger = AppLog(
            category: "ShortcutHandler", sink: sink, isDebugBuild: true
        )

        logger.log("Shortcut triggered")

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: logFile.path))
    }

    func testSwitchAloneWritesTheLineInAReleaseBuild() throws {
        let sink = try makeSink(enabled: true)
        let logger = AppLog(
            category: "ShortcutHandler", sink: sink, isDebugBuild: false
        )

        logger.log("Shortcut triggered")

        XCTAssertEqual(try readMessages(), [
            "[ShortcutHandler] Shortcut triggered"
        ])
    }

    func testNoticeReachesTheFileInAReleaseBuild() throws {
        let sink = try makeSink(enabled: true)
        let logger = AppLog(
            category: "Keyboard", sink: sink, isDebugBuild: false
        )

        logger.notice("Key presses are not reaching Flutter")

        XCTAssertEqual(try readMessages(), [
            "[Keyboard] Key presses are not reaching Flutter"
        ])
    }

    func testDebugOnlyNeverReachesTheFile() throws {
        let sink = try makeSink(enabled: true)
        let debugLog = AppLog(
            category: "ShortcutHandler", sink: sink, isDebugBuild: true
        )
        let releaseLog = AppLog(
            category: "VariantHandler", sink: sink, isDebugBuild: false
        )

        debugLog.log("Shortcut triggered")
        debugLog.debugOnly("Debug detail")
        releaseLog.log("Rewrite complete")
        releaseLog.debugOnly("Release detail")

        XCTAssertEqual(try readMessages(), [
            "[ShortcutHandler] Shortcut triggered",
            "[VariantHandler] Rewrite complete"
        ])
    }

    func testReleaseBuildNeverBuildsADebugOnlyMessage() {
        let logger = AppLog(category: "ShortcutHandler", isDebugBuild: false)
        var evaluated = false
        func message() -> String {
            evaluated = true
            return "Debug detail"
        }

        logger.debugOnly(message())

        XCTAssertFalse(evaluated)
    }

    func testDebugBuildBuildsTheDebugOnlyMessage() {
        let logger = AppLog(category: "ShortcutHandler", isDebugBuild: true)
        var evaluated = false
        func message() -> String {
            evaluated = true
            return "Debug detail"
        }

        logger.debugOnly(message())

        XCTAssertTrue(evaluated)
    }

    func testNativeAndForwardedLinesKeepTheirOrder() throws {
        let sink = try makeSink(enabled: true)
        let first = AppLog(
            category: "ShortcutHandler", sink: sink, isDebugBuild: false
        )
        let second = AppLog(
            category: "VariantHandler", sink: sink, isDebugBuild: false
        )

        first.log("Shortcut triggered")
        sink.append(category: "ShortcutService", message: "Status received")
        second.log("Rewrite complete")

        XCTAssertEqual(try readMessages(), [
            "[ShortcutHandler] Shortcut triggered",
            "[ShortcutService] Status received",
            "[VariantHandler] Rewrite complete"
        ])
    }

    func testLoggerWithoutItsOwnSinkWritesToTheSharedOne() throws {
        let sink = try makeSink(enabled: true)
        AppLog.sharedSink = nil
        let logger = AppLog(category: "ShortcutHandler", isDebugBuild: false)

        logger.log("Shortcut triggered")

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: logFile.path))

        AppLog.sharedSink = sink
        logger.log("Shortcut registered")

        XCTAssertEqual(try readMessages(), [
            "[ShortcutHandler] Shortcut registered"
        ])
    }

    private var logFile: URL {
        rootDirectory.appendingPathComponent(LogFileSink.fileName)
    }

    private func makeSink(enabled: Bool) throws -> LogFileSink {
        let settings = DiagnosticsSettings(
            defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)),
            environment: [:],
            isDebugBuild: false,
            rootDirectory: rootDirectory
        )
        try settings.setEnabled(enabled)
        return LogFileSink(
            settings: settings,
            app: AppBuildInfo(
                version: "1.2.3", build: "42", bundleId: "example.test"
            ),
            systemVersion: "15.2",
            queue: queue,
            now: { Date(timeIntervalSince1970: 1_795_515_302.123) },
            reportFailure: { XCTFail($0) }
        )
    }

    /// Skips the header and timestamps so assertions focus on routing.
    private func readMessages() throws -> [String] {
        queue.sync {}
        let contents = try String(contentsOf: logFile, encoding: .utf8)
        return contents.split(separator: "\n").dropFirst().map { line in
            line.split(separator: " ", maxSplits: 1).dropFirst().joined()
        }
    }
}
