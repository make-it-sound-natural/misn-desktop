import Darwin
import Foundation
import os.log

/// Owns `app.log`: appends lines and rotates the file.
final class LogFileSink {
    static let fileName = "app.log"
    static let previousFileName = "app.1.log"

    private static let logger = OSLog(
        subsystem: AppDefaults.logSubsystem,
        category: "LogFileSink"
    )

    private let settings: DiagnosticsSettings
    private let headerMessage: String
    private let currentFile: URL
    private let previousFile: URL
    private let maxBytes: Int
    private let fileManager: FileManager
    private let queue: DispatchQueue
    private let now: () -> Date
    private let reportFailure: (String) -> Void

    /// The serial queue owns the formatter and the write failure state.
    private lazy var formatter = RequestRecord.Timestamp.makeFormatter()
    private var previousWriteFailed = false

    init(
        settings: DiagnosticsSettings,
        app: AppBuildInfo = .current,
        systemVersion: String =
            ProcessInfo.processInfo.operatingSystemVersionString,
        maxBytes: Int = 1_048_576,
        fileManager: FileManager = .default,
        queue: DispatchQueue = DispatchQueue(
            label: "com.makeitsoundnatural.log-file-sink",
            qos: .utility
        ),
        now: @escaping () -> Date = Date.init,
        reportFailure: @escaping (String) -> Void =
            LogFileSink.reportToSystemLog
    ) {
        self.settings = settings
        headerMessage = "\(AppDefaults.appName) \(app.version) " +
            "(\(app.build)), \(app.bundleId), macOS \(systemVersion)"
        currentFile = settings.rootDirectory.appendingPathComponent(
            Self.fileName, isDirectory: false
        )
        previousFile = settings.rootDirectory.appendingPathComponent(
            Self.previousFileName, isDirectory: false
        )
        self.maxBytes = maxBytes
        self.fileManager = fileManager
        self.queue = queue
        self.now = now
        self.reportFailure = reportFailure
    }

    /// Returns at once. Drops the line while diagnostics is off.
    func append(category: String, message: String) {
        guard settings.isEnabled else { return }
        let date = now()

        queue.async {
            do {
                try self.write(category: category, message: message, date: date)
                self.previousWriteFailed = false
            } catch {
                guard !self.previousWriteFailed else { return }
                self.previousWriteFailed = true
                self.reportFailure(String(describing: error))
            }
        }
    }

    /// Removes both log files on the queue; `completion` runs there.
    func deleteAll(completion: @escaping (Error?) -> Void) {
        queue.async {
            var firstError: Error?
            for file in [self.currentFile, self.previousFile] {
                do {
                    try self.removeIfPresent(file)
                } catch {
                    firstError = firstError ?? error
                }
            }
            completion(firstError)
        }
    }

    /// Reports outside the sink so a failed write cannot trigger another write.
    static func reportToSystemLog(_ message: String) {
        os_log("Log file write failed: %{private}@", log: logger, type: .error,
               message)
    }

    private func write(category: String, message: String, date: Date) throws {
        try settings.createRootDirectory()
        let timestamp = formatter.string(from: date)
        let line = "\(timestamp) [\(category)] \(message)\n"

        try withFolderLock {
            try self.write(line, timestamp: timestamp)
        }
    }

    /// Runs `body` while no other build writes or rotates the log.
    ///
    /// Two builds share the folder. Without the lock both can find the file
    /// full: one rotates it and starts a new one, then the other moves that
    /// new file over the full copy.
    private func withFolderLock(_ body: () throws -> Void) throws {
        let descriptor = open(
            settings.rootDirectory.path, O_RDONLY | O_CLOEXEC
        )
        guard descriptor >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        // Closing the descriptor releases the lock.
        defer { _ = close(descriptor) }

        while flock(descriptor, LOCK_EX) != 0 {
            guard errno == EINTR else {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
        }
        try body()
    }

    private func write(_ line: String, timestamp: String) throws {
        if let size = try currentFileSize() {
            if size < maxBytes {
                try appendToCurrentFile(line)
                return
            }
            try removeIfPresent(previousFile)
            try fileManager.moveItem(at: currentFile, to: previousFile)
        }

        let header = "\(timestamp) [App] \(headerMessage)\n"
        try Data((header + line).utf8).write(to: currentFile, options: .atomic)
    }

    /// Appends at the current end.
    private func appendToCurrentFile(_ line: String) throws {
        let descriptor = open(currentFile.path, O_WRONLY | O_APPEND | O_CLOEXEC)
        guard descriptor >= 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        defer { _ = close(descriptor) }

        let data = Data(line.utf8)
        try data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            let written = Darwin.write(
                descriptor, bytes.baseAddress, bytes.count
            )
            if written < 0 {
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
            }
            guard written == bytes.count else { throw POSIXError(.EIO) }
        }
    }

    /// Checks the current file each time because several builds share it.
    private func currentFileSize() throws -> Int? {
        do {
            let attributes = try fileManager.attributesOfItem(
                atPath: currentFile.path
            )
            guard let size = attributes[.size] as? NSNumber else {
                throw CocoaError(.fileReadUnknown, userInfo: [
                    NSFilePathErrorKey: currentFile.path
                ])
            }
            return size.intValue
        } catch let error as CocoaError where Self.isMissingFile(error) {
            return nil
        }
    }

    private func removeIfPresent(_ file: URL) throws {
        do {
            try fileManager.removeItem(at: file)
        } catch let error as CocoaError where Self.isMissingFile(error) {
            return
        }
    }

    private static func isMissingFile(_ error: CocoaError) -> Bool {
        error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile
    }
}
