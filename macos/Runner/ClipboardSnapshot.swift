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
