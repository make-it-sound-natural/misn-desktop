import XCTest
@testable import Make_It_Sound_Natural

/// Exercises the sink through its queue and the files it writes.
final class LogFileSinkTests: XCTestCase {
    private let suiteName = "LogFileSinkTests.\(UUID().uuidString)"
    private let fileManager = FileManager.default
    private let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let queue = DispatchQueue(label: "LogFileSinkTests")
    private var nextDate = Date(timeIntervalSince1970: 1_795_515_302.123)
    private var failures: [String] = []

    override func tearDown() {
        queue.sync {}
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? fileManager.removeItem(at: rootDirectory)
        super.tearDown()
    }

    func testSwitchOffWritesNothing() throws {
        let sink = makeSink(settings: try makeSettings())

        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: rootDirectory.path))
    }

    func testDebugVariablesAloneWriteNothing() throws {
        let settings = try makeSettings(
            environment: [
                "MISN_SAVE_ACCESSIBILITY_CONTEXT": "1",
                "MISN_SAVE_SCREENSHOT_CONTEXT": "1"
            ],
            isDebugBuild: true
        )
        let sink = makeSink(settings: settings)
        XCTAssertTrue(settings.recordsRequests)
        XCTAssertFalse(settings.isEnabled)

        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: rootDirectory.path))
    }

    func testFirstLineStartsTheFileWithAHeader() throws {
        let sink = makeSink(settings: try makeSettings(enabled: true))

        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")

        let expected = "2026-11-24T10:15:02.123Z " +
            "[ShortcutHandler] Shortcut triggered\n"
        XCTAssertEqual(try readLog(), header() + expected)
    }

    func testLinesAreAppendedInTheOrderTheyWereHandedOver() throws {
        let sink = makeSink(settings: try makeSettings(enabled: true))

        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")
        sink.append(category: "ClipboardService", message: "Selection copied")
        sink.append(category: "VariantHandler", message: "Rewrite complete")

        XCTAssertEqual(
            try readLog(),
            header() +
                line("ShortcutHandler", "Shortcut triggered", second: "02") +
                line("ClipboardService", "Selection copied", second: "03") +
                line("VariantHandler", "Rewrite complete", second: "04")
        )
    }

    func testAnExistingFileIsContinuedWithoutANewHeader() throws {
        let settings = try makeSettings(enabled: true)
        let first = makeSink(settings: settings)
        first.append(category: "ShortcutHandler", message: "Shortcut triggered")
        queue.sync {}

        let second = makeSink(settings: settings)
        second.append(category: "VariantHandler", message: "Rewrite complete")

        XCTAssertEqual(
            try readLog(),
            header() +
                line("ShortcutHandler", "Shortcut triggered", second: "02") +
                line("VariantHandler", "Rewrite complete", second: "03")
        )
    }

    func testFileAtTheLimitRotatesBeforeTheNextLine() throws {
        let earlier = header() +
            line("ShortcutHandler", "⌘ Shortcut triggered", second: "02") +
            line("ClipboardService", "Selection copied", second: "03")
        let sink = makeSink(
            settings: try makeSettings(enabled: true),
            maxBytes: earlier.utf8.count
        )
        sink.append(
            category: "ShortcutHandler", message: "⌘ Shortcut triggered"
        )
        sink.append(category: "ClipboardService", message: "Selection copied")
        XCTAssertEqual(try readLog(), earlier)
        XCTAssertEqual(try fileNames(), ["app.log"])

        sink.append(category: "VariantHandler", message: "Rewrite complete")

        XCTAssertEqual(try readLog("app.1.log"), earlier)
        XCTAssertEqual(
            try readLog(),
            header(second: "04") +
                line("VariantHandler", "Rewrite complete", second: "04")
        )
    }

    func testSecondRotationReplacesThePreviousFile() throws {
        let sink = makeSink(
            settings: try makeSettings(enabled: true), maxBytes: 1
        )

        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")
        sink.append(category: "ClipboardService", message: "Selection copied")
        sink.append(category: "VariantHandler", message: "Rewrite complete")

        XCTAssertEqual(try fileNames(), ["app.1.log", "app.log"])
        XCTAssertEqual(
            try readLog("app.1.log"),
            header(second: "03") +
                line("ClipboardService", "Selection copied", second: "03")
        )
        XCTAssertEqual(
            try readLog(),
            header(second: "04") +
                line("VariantHandler", "Rewrite complete", second: "04")
        )
    }

    func testASecondSinkWaitsForARotationInProgress() throws {
        let settings = try makeSettings(enabled: true)
        let full = header() +
            line("ShortcutHandler", "Shortcut triggered", second: "02") +
            line("ClipboardService", "Selection copied", second: "03")
        let pausing = PausingFileManager()
        let otherQueue = DispatchQueue(label: "LogFileSinkTests.other")
        let rotating = makeSink(
            settings: settings, maxBytes: full.utf8.count,
            fileManager: pausing
        )
        let other = makeSink(
            settings: settings, maxBytes: full.utf8.count, queue: otherQueue
        )
        other.append(category: "ShortcutHandler", message: "Shortcut triggered")
        other.append(category: "ClipboardService", message: "Selection copied")
        otherQueue.sync {}

        rotating.append(category: "VariantHandler", message: "Rewrite complete")
        XCTAssertEqual(pausing.paused.wait(timeout: .now() + 5), .success)
        other.append(category: "StatusBubble", message: "Bubble hidden")
        otherQueue.async { pausing.resume.signal() }
        otherQueue.sync {}

        XCTAssertEqual(try readLog("app.1.log"), full)
        XCTAssertEqual(
            try readLog(),
            header(second: "04") +
                line("VariantHandler", "Rewrite complete", second: "04") +
                line("StatusBubble", "Bubble hidden", second: "05")
        )
        XCTAssertEqual(failures, [])
    }

    func testTurningTheSwitchOffStopsWritingAndKeepsTheFile() throws {
        let settings = try makeSettings(enabled: true)
        let sink = makeSink(settings: settings)
        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")
        let original = try readLog()

        try settings.setEnabled(false)
        sink.append(category: "VariantHandler", message: "Rewrite complete")

        XCTAssertEqual(try readLog(), original)
    }

    func testDeleteAllRemovesBothLogFilesAndNothingElse() throws {
        let settings = try makeSettings(enabled: true)
        let sink = makeSink(settings: settings, maxBytes: 1)
        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")
        sink.append(category: "VariantHandler", message: "Rewrite complete")
        XCTAssertEqual(try fileNames(), ["app.1.log", "app.log"])
        try fileManager.createDirectory(
            at: settings.requestsDirectory, withIntermediateDirectories: false
        )
        let startupLog = rootDirectory.appendingPathComponent("start-1.log")
        let startupContents = Data("Startup complete\n".utf8)
        try startupContents.write(to: startupLog)

        for _ in 0..<2 {
            let deleted = expectation(description: "Deletion completed")
            sink.deleteAll { error in
                XCTAssertNil(error)
                deleted.fulfill()
            }
            wait(for: [deleted], timeout: 5)
            XCTAssertEqual(try fileNames(), ["requests", "start-1.log"])
        }
        XCTAssertEqual(try Data(contentsOf: startupLog), startupContents)
    }

    func testALineAfterDeleteAllStartsAFreshFile() throws {
        let sink = makeSink(settings: try makeSettings(enabled: true))
        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")
        sink.append(category: "ClipboardService", message: "Selection copied")

        let deleted = expectation(description: "Deletion completed")
        sink.deleteAll { error in
            XCTAssertNil(error)
            deleted.fulfill()
        }
        sink.append(category: "VariantHandler", message: "Rewrite complete")

        wait(for: [deleted], timeout: 5)
        XCTAssertEqual(
            try readLog(),
            header(second: "04") +
                line("VariantHandler", "Rewrite complete", second: "04")
        )
    }

    func testAppendReturnsBeforeAnyFileWork() throws {
        let sink = makeSink(settings: try makeSettings(enabled: true))
        try fileManager.removeItem(at: rootDirectory)
        let caller = DispatchQueue(label: "LogFileSinkTests.caller")
        let returned = expectation(description: "Append returned")
        queue.suspend()

        caller.async {
            sink.append(category: "ShortcutHandler", message: "Triggered")
            returned.fulfill()
        }
        wait(for: [returned], timeout: 5)
        XCTAssertFalse(fileManager.fileExists(atPath: rootDirectory.path))
        queue.resume()
        caller.sync {}

        XCTAssertEqual(
            try readLog(),
            header() + line("ShortcutHandler", "Triggered", second: "02")
        )
    }

    func testWriteFailureDropsTheLineAndTheNextLineTriesAgain() throws {
        let sink = makeSink(settings: try makeSettings(enabled: true))
        try obstructRootDirectory()

        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")
        queue.sync {}
        XCTAssertEqual(failures.count, 1)
        try restoreRootDirectory()
        sink.append(category: "VariantHandler", message: "Rewrite complete")

        XCTAssertEqual(
            try readLog(),
            header(second: "03") +
                line("VariantHandler", "Rewrite complete", second: "03")
        )
    }

    func testAFailureStreakIsReportedOnce() throws {
        let sink = makeSink(settings: try makeSettings(enabled: true))
        try obstructRootDirectory()
        for _ in 0..<3 {
            sink.append(category: "ShortcutHandler", message: "Triggered")
        }

        queue.sync {}
        XCTAssertEqual(failures.count, 1)
        try restoreRootDirectory()
        sink.append(category: "VariantHandler", message: "Rewrite complete")
        XCTAssertEqual(
            try readLog(),
            header(second: "05") +
                line("VariantHandler", "Rewrite complete", second: "05")
        )
        try obstructRootDirectory()
        sink.append(category: "ShortcutHandler", message: "Shortcut triggered")

        queue.sync {}
        XCTAssertEqual(failures.count, 2)
    }
}

private extension LogFileSinkTests {
    func makeSettings(
        enabled: Bool = false,
        environment: [String: String] = [:],
        isDebugBuild: Bool = false
    ) throws -> DiagnosticsSettings {
        let settings = DiagnosticsSettings(
            defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)),
            environment: environment,
            isDebugBuild: isDebugBuild,
            rootDirectory: rootDirectory
        )
        try settings.setEnabled(enabled)
        return settings
    }

    func makeSink(
        settings: DiagnosticsSettings,
        maxBytes: Int = 1_048_576,
        fileManager: FileManager = .default,
        queue: DispatchQueue? = nil
    ) -> LogFileSink {
        LogFileSink(
            settings: settings,
            app: AppBuildInfo(
                version: "1.2.3", build: "42", bundleId: "example.test"
            ),
            systemVersion: "15.2",
            maxBytes: maxBytes,
            fileManager: fileManager,
            queue: queue ?? self.queue,
            now: {
                let date = self.nextDate
                self.nextDate.addTimeInterval(1)
                return date
            },
            reportFailure: { self.failures.append($0) }
        )
    }

    func header(second: String = "02") -> String {
        line(
            "App", "Make It Sound Natural 1.2.3 (42), example.test, macOS 15.2",
            second: second
        )
    }

    func line(
        _ category: String, _ message: String, second: String
    ) -> String {
        "2026-11-24T10:15:\(second).123Z [\(category)] \(message)\n"
    }

    func fileNames() throws -> [String] {
        queue.sync {}
        return try fileManager.contentsOfDirectory(
            atPath: rootDirectory.path
        ).sorted()
    }

    func readLog(_ name: String = "app.log") throws -> String {
        queue.sync {}
        return try String(
            contentsOf: rootDirectory.appendingPathComponent(name),
            encoding: .utf8
        )
    }

    func obstructRootDirectory() throws {
        try fileManager.removeItem(at: rootDirectory)
        let file = URL(fileURLWithPath: rootDirectory.path)
        try Data("Obstruction".utf8).write(to: file)
    }

    func restoreRootDirectory() throws {
        try fileManager.removeItem(at: rootDirectory)
        try fileManager.createDirectory(
            at: rootDirectory, withIntermediateDirectories: true
        )
    }
}

/// Holds a rotation between its size check and its first file change, the
/// point where a second sink used to rotate the same file.
private final class PausingFileManager: FileManager {
    let paused = DispatchSemaphore(value: 0)
    let resume = DispatchSemaphore(value: 0)

    override func removeItem(at url: URL) throws {
        paused.signal()
        // A sink that waits for the rotation never signals; go on without it.
        _ = resume.wait(timeout: .now() + 0.3)
        try super.removeItem(at: url)
    }
}
