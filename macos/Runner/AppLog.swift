import Foundation
import os.log

/// The one logging entry point for native code.
struct AppLog {
    /// The file every `AppLog` created without a sink writes to. Launch
    /// assigns it once before any other thread logs, so access needs no lock.
    /// It stays `nil` in the XCTest host unless a test supplies a sink.
    static var sharedSink: LogFileSink?

    private let category: String
    private let sink: LogFileSink?
    private let isDebugBuild: Bool
    private let logger: OSLog

    init(
        category: String,
        sink: LogFileSink? = nil,
        isDebugBuild: Bool = DiagnosticsSettings.isDebugBuildDefault
    ) {
        self.category = category
        self.sink = sink
        self.isDebugBuild = isDebugBuild
        logger = OSLog(
            subsystem: AppDefaults.logSubsystem,
            category: category
        )
    }

    /// Writes a message that is safe to persist.
    func log(_ message: String) {
        os_log("%{private}@", log: logger, type: .debug, message)
        printAndAppend(message)
    }

    /// Writes a message that must be readable after a restart without the
    /// switch: macOS keeps it on disk and shows it unredacted in `log show`.
    func notice(_ message: String) {
        os_log("%{public}@", log: logger, type: .default, message)
        printAndAppend(message)
    }

    private func printAndAppend(_ message: String) {
        if isDebugBuild {
            let timestamp = String(format: "%.3f", Date().timeIntervalSince1970)
            print("⏱️ [\(timestamp)] [\(category)] \(message)")
        }
        (sink ?? AppLog.sharedSink)?.append(
            category: category, message: message
        )
    }

    /// Writes how long a text from outside is. The text itself, which must not
    /// be persisted, goes only to the debug console.
    func logSize(of text: Data, as name: String) {
        let size = "\(text.count) bytes"
        log("\(name): \(size)")
        debugOnly("\(name): \(String(data: text, encoding: .utf8) ?? size)")
    }

    /// Builds and prints the message only for the debug console.
    func debugOnly(_ message: @autoclosure () -> String) {
        guard isDebugBuild else { return }
        print("🔍 [\(category)] \(message())")
    }
}
