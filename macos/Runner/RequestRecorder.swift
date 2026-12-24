import Foundation

/// Queues request records, screenshots, and retention work on a serial queue.
final class RequestRecorder {
    private let settings: DiagnosticsSettings
    private let app: AppBuildInfo
    private let maxRequests: Int
    private let fileManager: FileManager
    private let queue: DispatchQueue
    private let now: () -> Date
    private let appLog: AppLog

    init(
        settings: DiagnosticsSettings,
        app: AppBuildInfo = .current,
        maxRequests: Int = 20,
        fileManager: FileManager = .default,
        queue: DispatchQueue = DispatchQueue(
            label: "com.makeitsoundnatural.request-recorder",
            qos: .utility
        ),
        now: @escaping () -> Date = Date.init
    ) {
        self.settings = settings
        appLog = AppLog(
            category: "RequestRecorder",
            isDebugBuild: settings.isDebugBuild
        )
        self.app = app
        self.maxRequests = maxRequests
        self.fileManager = fileManager
        self.queue = queue
        self.now = now
    }

    /// Captures the start time and returns a handle before any file work.
    func begin(_ request: RecordedRequest) -> RequestRecordHandle? {
        guard settings.recordsRequests else { return nil }

        let record = RequestRecord(app: app, startedAt: now(), request: request)
        let handle = RequestRecordHandle(
            record: record,
            fileManager: fileManager,
            queue: queue,
            log: appLog.log
        )
        queue.async {
            self.save(record, screenshot: request.screenshot, handle: handle)
        }
        return handle
    }

    /// Drains earlier writes before removing the request folder.
    func deleteAll() throws {
        try queue.sync {
            do {
                try fileManager.removeItem(at: settings.requestsDirectory)
            } catch let error as CocoaError
                where error.code == .fileNoSuchFile {
                return
            }
        }
    }

    private func save(
        _ record: RequestRecord,
        screenshot: LLMService.ScreenshotAttachment?,
        handle: RequestRecordHandle
    ) {
        var savedScreenshot: URL?
        do {
            let directory = settings.requestsDirectory
            try fileManager.createDirectory(
                at: directory,
                withIntermediateDirectories: true
            )
            let timestamp = RequestRecord.Timestamp.makeFormatter()
                .string(from: record.startedAt.date)
                .replacingOccurrences(of: ":", with: "-")
            let url = directory.appendingPathComponent(
                "\(timestamp)-\(record.source).json"
            )
            savedScreenshot = saveScreenshot(
                screenshot,
                to: url.deletingPathExtension().appendingPathExtension("jpg")
            )
            try handle.writeInitial(
                to: url,
                screenshotFile: savedScreenshot?.lastPathComponent
            )
        } catch {
            handle.deactivate()
            if let savedScreenshot {
                try? fileManager.removeItem(at: savedScreenshot)
            }
            appLog.log("Request record save failed: \(error)")
            return
        }

        do {
            try prune()
        } catch {
            appLog.log("Request record pruning failed: \(error)")
        }
    }

    private func saveScreenshot(
        _ screenshot: LLMService.ScreenshotAttachment?,
        to url: URL
    ) -> URL? {
        guard let screenshot else { return nil }
        guard let data = Data(base64Encoded: screenshot.base64Data) else {
            appLog.log("Request screenshot save failed: invalid base64")
            return nil
        }
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            appLog.log("Request screenshot save failed: \(error)")
            return nil
        }
    }

    private func prune() throws {
        let files = try fileManager.contentsOfDirectory(
            at: settings.requestsDirectory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let requests = Dictionary(grouping: files) {
            $0.deletingPathExtension().lastPathComponent
        }
        let expired = requests.keys.sorted().dropLast(maxRequests)
        for name in expired {
            for file in requests[name, default: []] {
                try fileManager.removeItem(at: file)
            }
        }
    }
}

/// Owns the in-memory record and updates its file as the request completes.
final class RequestRecordHandle {
    private let lock = NSLock()
    /// The record and active flag are protected by the lock.
    private var record: RequestRecord
    private var isActive = true
    /// Tracks the path of a successful initial write on the write queue.
    private var fileURL: URL?
    private let fileManager: FileManager
    private let queue: DispatchQueue
    private let log: (String) -> Void

    fileprivate init(
        record: RequestRecord,
        fileManager: FileManager,
        queue: DispatchQueue,
        log: @escaping (String) -> Void
    ) {
        self.record = record
        self.fileManager = fileManager
        self.queue = queue
        self.log = log
    }

    /// Replaces the recorded prompt with the one an attempt sends. Queues a
    /// rewrite of this handle's file only when the prompt differs.
    func setSystemPrompt(_ prompt: String) {
        update { record in
            guard record.request.systemPrompt != prompt else { return false }
            record.request.systemPrompt = prompt
            return true
        }
    }

    /// Queues a rewrite of this handle's file unless the handle is inert.
    func finish(content: String?, error: String?) {
        updateResponse {
            $0.fullContent = content
            $0.error = error
        }
    }

    /// Adds an error that shows up only after `finish`, and keeps the answer.
    func setError(_ error: String) {
        updateResponse { $0.error = error }
    }

    /// Queues a rewrite of this handle's file unless the handle is inert.
    func setPastedVariant(_ variant: String) {
        updateResponse { $0.pastedVariant = variant }
    }

    /// Saves the first snapshot before any queued response writes run.
    fileprivate func writeInitial(to url: URL, screenshotFile: String?) throws {
        lock.lock()
        record.request.screenshotFile = screenshotFile
        lock.unlock()
        try write(to: url)
        fileURL = url
    }

    /// Disables queued rewrites and prevents new ones from being queued.
    fileprivate func deactivate() {
        fileURL = nil
        lock.lock()
        isActive = false
        lock.unlock()
    }

    private func updateResponse(
        _ change: (inout RequestRecord.Response) -> Void
    ) {
        update { record in
            var response = record.response ?? RequestRecord.Response()
            change(&response)
            record.response = response
            return true
        }
    }

    /// `change` returns whether the record now differs from its file.
    private func update(_ change: (inout RequestRecord) -> Bool) {
        lock.lock()
        defer { lock.unlock() }
        guard isActive, change(&record) else { return }

        queue.async {
            self.rewrite()
        }
    }

    private func rewrite() {
        guard let fileURL else { return }
        guard fileManager.fileExists(atPath: fileURL.path) else {
            deactivate()
            return
        }
        do {
            try write(to: fileURL)
        } catch {
            deactivate()
            log("Request record update failed: \(error)")
        }
    }

    private func write(to url: URL) throws {
        lock.lock()
        let snapshot = record
        lock.unlock()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [
            .prettyPrinted, .sortedKeys, .withoutEscapingSlashes
        ]
        try encoder.encode(snapshot).write(to: url, options: .atomic)
    }
}
