import Cocoa

/// Snapshot of concrete pasteboard items and representations.
///
/// Promised file types are treated as uncapturable (`isComplete == false`),
/// only the highest-priority raster image flavor per item is read so lazy
/// providers are not materialized unnecessarily, and reading stops once the
/// cumulative byte budget is exceeded.
struct ClipboardSnapshot {
    /// A single pasteboard item's ordered representations.
    struct Item {
        let representations: [(type: NSPasteboard.PasteboardType, data: Data)]
    }

    let items: [Item]
    /// `true` when the pasteboard was empty or every item was read within budget
    /// without encountering promised-file metadata.
    let isComplete: Bool

    var isEmpty: Bool {
        items.isEmpty
    }

    /// `true` when any captured item contains a non-plain-text representation.
    var containsNonText: Bool {
        items.contains { item in
            item.representations.contains { !Self.plainTextTypes.contains($0.type) }
        }
    }

    private static let promisedTypePrefix = "com.apple.pasteboard.promised-"
    private static let promisedTypes: Set<String> = [
        "com.apple.NSFilePromiseItemMetaData",
        "com.apple.pasteboard.NSFilePromiseID"
    ]
    private static let preferredRasterImageTypes: [NSPasteboard.PasteboardType] = [
        .png,
        .tiff,
        NSPasteboard.PasteboardType("public.jpeg"),
        NSPasteboard.PasteboardType("public.heic"),
        NSPasteboard.PasteboardType("com.compuserve.gif"),
        NSPasteboard.PasteboardType("com.apple.pict")
    ]
    private static let rasterImageTypeSet = Set(preferredRasterImageTypes)
    private static let plainTextTypes: Set<NSPasteboard.PasteboardType> = [
        .string,
        NSPasteboard.PasteboardType("public.utf16-external-plain-text"),
        NSPasteboard.PasteboardType("public.utf16-plain-text"),
        NSPasteboard.PasteboardType("NSStringPboardType")
    ]

    static func capture(
        from pasteboard: NSPasteboard,
        maxBytes: Int,
        log: AppLog
    ) -> ClipboardSnapshot {
        guard let pasteboardItems = pasteboard.pasteboardItems,
              !pasteboardItems.isEmpty else {
            return ClipboardSnapshot(items: [], isComplete: true)
        }

        var totalBytes = 0
        var snapshotItems: [Item] = []

        for item in pasteboardItems {
            if item.types.contains(where: isPromisedType) {
                log.log("Clipboard contains promised file; skipping restore")
                return ClipboardSnapshot(items: [], isComplete: false)
            }
            guard let representations = readRepresentations(
                from: item,
                maxBytes: maxBytes,
                totalBytes: &totalBytes,
                log: log
            ) else {
                return ClipboardSnapshot(items: [], isComplete: false)
            }
            snapshotItems.append(Item(representations: representations))
        }

        return ClipboardSnapshot(items: snapshotItems, isComplete: true)
    }

    func write(to pasteboard: NSPasteboard, log: AppLog) -> Bool {
        guard isComplete else { return false }

        pasteboard.clearContents()
        if isEmpty {
            return true
        }

        let pasteboardItems: [NSPasteboardItem] = items.map { item in
            let pasteboardItem = NSPasteboardItem()
            for representation in item.representations {
                pasteboardItem.setData(
                    representation.data,
                    forType: representation.type
                )
            }
            return pasteboardItem
        }

        let written = pasteboard.writeObjects(pasteboardItems)
        if !written {
            log.log("Failed to restore \(pasteboardItems.count) clipboard items")
        }
        return written
    }

    private static func isPromisedType(
        _ type: NSPasteboard.PasteboardType
    ) -> Bool {
        type.rawValue.hasPrefix(promisedTypePrefix) ||
            promisedTypes.contains(type.rawValue)
    }

    private static func filterTypes(
        _ types: [NSPasteboard.PasteboardType]
    ) -> [NSPasteboard.PasteboardType] {
        let chosenRaster = preferredRasterImageTypes.first { types.contains($0) }
        return types.filter { !rasterImageTypeSet.contains($0) || $0 == chosenRaster }
    }

    private static func readRepresentations(
        from item: NSPasteboardItem,
        maxBytes: Int,
        totalBytes: inout Int,
        log: AppLog
    ) -> [(type: NSPasteboard.PasteboardType, data: Data)]? {
        let candidateTypes = filterTypes(item.types)
        var representations: [(
            type: NSPasteboard.PasteboardType,
            data: Data
        )] = []

        for type in candidateTypes {
            if totalBytes >= maxBytes {
                log.log(
                    "Clipboard snapshot reached cumulative \(maxBytes)-byte " +
                    "budget; skipping restore"
                )
                return nil
            }
            guard let data = item.data(forType: type) else { continue }
            if totalBytes + data.count > maxBytes {
                log.log(
                    "Clipboard snapshot exceeded cumulative \(maxBytes)-byte " +
                    "budget (current: \(totalBytes) bytes, next: " +
                    "\(data.count) bytes); skipping restore"
                )
                return nil
            }
            totalBytes += data.count
            representations.append((type: type, data: data))
        }

        if representations.isEmpty {
            log.log("Clipboard item had no readable data; skipping restore")
            return nil
        }
        return representations
    }
}

/// Service for capturing and managing clipboard operations.
class ClipboardService {
    static let transientType = NSPasteboard.PasteboardType(
        "org.nspasteboard.TransientType"
    )
    static let autoGeneratedType = NSPasteboard.PasteboardType(
        "org.nspasteboard.AutoGeneratedType"
    )
    static let defaultMaxSnapshotBytes = 100 * 1024 * 1024

    private struct PendingRestore {
        let snapshot: ClipboardSnapshot
        let expectedChangeCount: Int
    }

    private struct PollRequest {
        let timeout: Int
        let pollIntervalMicroseconds: useconds_t
        let pasteboard: NSPasteboard
        let oldChangeCount: Int
        let snapshot: ClipboardSnapshot
    }

    private static var pendingRestores: [NSPasteboard.Name: PendingRestore] = [:]
    private static let appLog = AppLog(category: "ClipboardService")

    /// Captures a bounded snapshot of `pasteboard`, stopping if promised-file
    /// metadata is present or cumulative bytes exceed `maxBytes`.
    static func snapshot(
        from pasteboard: NSPasteboard = .general,
        maxBytes: Int = defaultMaxSnapshotBytes
    ) -> ClipboardSnapshot {
        onMainSync {
            ClipboardSnapshot.capture(
                from: pasteboard,
                maxBytes: maxBytes,
                log: appLog
            )
        }
    }

    /// Restores `snapshot` when `snapshot.isComplete` and
    /// `pasteboard.changeCount` still matches `expectedChangeCount`.
    @discardableResult
    static func restore(
        _ snapshot: ClipboardSnapshot,
        expectedChangeCount: Int,
        pasteboard: NSPasteboard = .general
    ) -> Bool {
        onMainSync {
            guard pasteboard.changeCount == expectedChangeCount else {
                if pendingRestores[pasteboard.name]?.expectedChangeCount ==
                    expectedChangeCount {
                    pendingRestores.removeValue(forKey: pasteboard.name)
                }
                appLog.log(
                    "Skipping clipboard restore because pasteboard changed"
                )
                return false
            }
            pendingRestores.removeValue(forKey: pasteboard.name)
            return snapshot.write(to: pasteboard, log: appLog)
        }
    }

    /// Snapshots `pasteboard` (adopting any active pending paste restore),
    /// writes `text` with transient markers so clipboard managers ignore it,
    /// and returns the snapshot plus resulting `changeCount`.
    static func snapshotAndSetTransientContent(
        _ text: String,
        pasteboard: NSPasteboard = .general
    ) -> (snapshot: ClipboardSnapshot, changeCount: Int) {
        onMainSync {
            let previous = captureOrAdoptSnapshot(from: pasteboard)
            pasteboard.clearContents()

            let item = NSPasteboardItem()
            item.setString(text, forType: .string)
            item.setData(Data(), forType: transientType)
            item.setData(Data(), forType: autoGeneratedType)

            if !pasteboard.writeObjects([item]) {
                appLog.log("Failed to write transient clipboard content")
            }
            let writtenCount = pasteboard.changeCount
            pendingRestores[pasteboard.name] = PendingRestore(
                snapshot: previous,
                expectedChangeCount: writtenCount
            )
            return (snapshot: previous, changeCount: writtenCount)
        }
    }

    /// Captures currently selected text by simulating Cmd+C.
    ///
    /// Restores the prior clipboard on the main thread as soon as a poll
    /// detects `pasteboard.changeCount` changed and the snapshot is complete.
    /// Leaves the clipboard untouched on timeout.
    /// - Parameters:
    ///   - timeout: Maximum number of poll attempts before timing out.
    ///   - pollIntervalMicroseconds: Delay between poll attempts in µs.
    ///   - pasteboard: Target pasteboard (defaults to `.general`).
    ///   - simulateKeyPress: Invoked on the main thread to trigger Cmd+C.
    ///   - completion: Called on the main queue with captured text or `nil`.
    static func captureSelectedText(
        timeout: Int = 20,
        pollIntervalMicroseconds: useconds_t = 50_000,
        pasteboard: NSPasteboard = .general,
        simulateKeyPress: @escaping () -> Void,
        completion: @escaping (String?) -> Void
    ) {
        // NSPasteboard is NOT thread-safe. All access must be on main thread.
        DispatchQueue.main.async {
            let snapshot = captureOrAdoptSnapshot(from: pasteboard)
            let oldChangeCount = pasteboard.changeCount

            appLog.log("Simulating Cmd+C")
            simulateKeyPress()

            pollForClipboardChange(
                PollRequest(
                    timeout: timeout,
                    pollIntervalMicroseconds: pollIntervalMicroseconds,
                    pasteboard: pasteboard,
                    oldChangeCount: oldChangeCount,
                    snapshot: snapshot
                ),
                completion: completion
            )
        }
    }

    /// Sets plain-text content in the clipboard without transient markers.
    static func setContent(
        _ text: String,
        pasteboard: NSPasteboard = .general
    ) {
        onMainSync {
            pendingRestores.removeValue(forKey: pasteboard.name)
            pasteboard.clearContents()
            pasteboard.setString(text, forType: .string)
        }
    }

    private static func onMainSync<T>(_ work: () -> T) -> T {
        if Thread.isMainThread {
            return work()
        }
        return DispatchQueue.main.sync(execute: work)
    }

    private static func captureOrAdoptSnapshot(
        from pasteboard: NSPasteboard,
        maxBytes: Int = defaultMaxSnapshotBytes
    ) -> ClipboardSnapshot {
        if let pending = pendingRestores[pasteboard.name] {
            if pasteboard.changeCount == pending.expectedChangeCount {
                return pending.snapshot
            }
            pendingRestores.removeValue(forKey: pasteboard.name)
        }
        return ClipboardSnapshot.capture(
            from: pasteboard,
            maxBytes: maxBytes,
            log: appLog
        )
    }

    private static func pollForClipboardChange(
        _ request: PollRequest,
        completion: @escaping (String?) -> Void
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let startTime = Date()
            var capturedText: String?
            var changed = false

            for _ in 0..<request.timeout {
                usleep(request.pollIntervalMicroseconds)
                let outcome = checkAndRestoreIfChanged(
                    pasteboard: request.pasteboard,
                    oldChangeCount: request.oldChangeCount,
                    snapshot: request.snapshot
                )
                if outcome.changed {
                    changed = true
                    capturedText = outcome.text
                    let elapsed = Date().timeIntervalSince(startTime)
                    DispatchQueue.main.async {
                        let formatted = String(format: "%.3f", elapsed)
                        appLog.log("Clipboard updated after \(formatted)s")
                    }
                    break
                }
            }

            if !changed {
                DispatchQueue.main.async {
                    appLog.log(
                        "Clipboard timeout after \(request.timeout) attempts"
                    )
                }
            }

            DispatchQueue.main.async {
                completion(capturedText)
            }
        }
    }

    private static func checkAndRestoreIfChanged(
        pasteboard: NSPasteboard,
        oldChangeCount: Int,
        snapshot: ClipboardSnapshot
    ) -> (changed: Bool, text: String?) {
        onMainSync {
            guard pasteboard.changeCount != oldChangeCount else {
                return (changed: false, text: nil)
            }
            let copied = pasteboard.string(forType: .string)
            pendingRestores.removeValue(forKey: pasteboard.name)
            if snapshot.isComplete {
                _ = snapshot.write(to: pasteboard, log: appLog)
            } else {
                appLog.log("Skipping post-copy restore for incomplete snapshot")
            }
            return (changed: true, text: copied)
        }
    }
}
