import XCTest
@testable import Make_It_Sound_Natural

/// Sends every `AppLog` line to `app.log` in a temporary folder.
///
/// Call `install()` in `setUpWithError` and `remove()` in `tearDown`.
final class TemporaryAppLog {
    let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private(set) var writeFailed = false

    private let suiteName = "TemporaryAppLog.\(UUID().uuidString)"
    private let queue = DispatchQueue(label: "TemporaryAppLog")

    func install() throws {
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
            reportFailure: { [weak self] _ in self?.writeFailed = true }
        )
    }

    /// Waits until the lines logged so far are on disk.
    func drain() {
        queue.sync {}
    }

    /// The log with every line logged so far. A failed write fails the test.
    func read() throws -> String {
        drain()
        XCTAssertFalse(writeFailed)
        let file = rootDirectory.appendingPathComponent(LogFileSink.fileName)
        return try String(contentsOf: file, encoding: .utf8)
    }

    func remove() {
        AppLog.sharedSink = nil
        drain()
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: rootDirectory)
    }
}
