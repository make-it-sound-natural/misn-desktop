import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

private final class LazyFlavorProvider: NSObject, NSPasteboardItemDataProvider {
    let payload: Data
    var requestedTypes: [NSPasteboard.PasteboardType] = []

    init(payload: Data) {
        self.payload = payload
    }

    func pasteboard(
        _ pasteboard: NSPasteboard?,
        item: NSPasteboardItem,
        provideDataForType type: NSPasteboard.PasteboardType
    ) {
        requestedTypes.append(type)
        item.setData(payload, forType: type)
    }
}

final class ClipboardServiceTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
    }

    override func tearDown() {
        ClipboardService.setContent("", pasteboard: pasteboard)
        pasteboard.releaseGlobally()
        pasteboard = nil
        super.tearDown()
    }

    func testCaptureSelectedTextPreservesPngAndSkipsLazyTiff() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let lazyTiff = LazyFlavorProvider(payload: Data(repeating: 0x11, count: 16))
        let item = NSPasteboardItem()
        item.setData(pngData, forType: .png)
        item.setDataProvider(lazyTiff, forTypes: [.tiff])
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))

        let captured = captureSelectedText {
            self.pasteboard.clearContents()
            self.pasteboard.setString("selected text", forType: .string)
        }

        XCTAssertEqual(captured, "selected text")
        XCTAssertTrue(lazyTiff.requestedTypes.isEmpty)
        XCTAssertNil(pasteboard.string(forType: .string))
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    func testCaptureSelectedTextPreservesTiffWhenNoPng() {
        let tiffData = Data([0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00])
        writeItem([(type: .tiff, data: tiffData)])

        let captured = captureSelectedText {
            self.pasteboard.clearContents()
            self.pasteboard.setString("selected text", forType: .string)
        }

        XCTAssertEqual(captured, "selected text")
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .tiff), tiffData)
    }

    func testCaptureSelectedTextPreservesRichTextAndPlainTextInOrder() {
        let rtfData = Data("{\\rtf1\\ansi Hello}".utf8)
        let plainData = Data("Hello".utf8)
        writeItem([(type: .rtf, data: rtfData), (type: .string, data: plainData)])
        let expectedTypes = pasteboard.pasteboardItems?.first?.types ?? []

        let captured = captureSelectedText {
            self.pasteboard.clearContents()
            self.pasteboard.setString("newly selected", forType: .string)
        }

        XCTAssertEqual(captured, "newly selected")
        let item = pasteboard.pasteboardItems?.first
        XCTAssertEqual(item?.types, expectedTypes)
        XCTAssertEqual(item?.data(forType: .rtf), rtfData)
        XCTAssertEqual(item?.data(forType: .string), plainData)
    }

    func testCaptureSelectedTextPreservesMultipleItems() {
        let firstURL = Data("file:///tmp/first.png".utf8)
        let secondURL = Data("file:///tmp/second.png".utf8)
        let firstItem = NSPasteboardItem()
        firstItem.setData(firstURL, forType: .fileURL)
        let secondItem = NSPasteboardItem()
        secondItem.setData(secondURL, forType: .fileURL)
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([firstItem, secondItem]))

        let captured = captureSelectedText {
            self.pasteboard.clearContents()
            self.pasteboard.setString("copied selection", forType: .string)
        }

        XCTAssertEqual(captured, "copied selection")
        let items = pasteboard.pasteboardItems ?? []
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].data(forType: .fileURL), firstURL)
        XCTAssertEqual(items[1].data(forType: .fileURL), secondURL)
    }

    func testCaptureSelectedTextPreservesEmptyClipboard() {
        pasteboard.clearContents()

        let captured = captureSelectedText {
            self.pasteboard.clearContents()
            self.pasteboard.setString("copied", forType: .string)
        }

        XCTAssertEqual(captured, "copied")
        XCTAssertTrue((pasteboard.pasteboardItems ?? []).isEmpty)
    }

    func testCaptureSelectedTextTimeoutLeavesPasteboardUntouched() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47])
        writeItem([(type: .png, data: pngData)])
        let changeCountBefore = pasteboard.changeCount

        let captured = captureSelectedText(timeout: 2) {}

        XCTAssertNil(captured)
        XCTAssertEqual(pasteboard.changeCount, changeCountBefore)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    func testOverCapSnapshotStopsReadingAndSkipsRestore() {
        let firstItem = NSPasteboardItem()
        firstItem.setData(Data(repeating: 0xAA, count: 32), forType: .png)
        let lazySecond = LazyFlavorProvider(payload: Data("never".utf8))
        let secondItem = NSPasteboardItem()
        secondItem.setDataProvider(lazySecond, forTypes: [.string])
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([firstItem, secondItem]))

        let snapshot = ClipboardService.snapshot(from: pasteboard, maxBytes: 16)
        XCTAssertFalse(snapshot.isComplete)
        XCTAssertTrue(lazySecond.requestedTypes.isEmpty)

        XCTAssertFalse(restore(snapshot, expectedCount: pasteboard.changeCount))
        XCTAssertEqual(pasteboard.pasteboardItems?.count, 2)
    }

    func testPromisedFileMarksSnapshotIncompleteAndSkipsRestore() {
        let promiseID = NSPasteboard.PasteboardType("com.apple.pasteboard.NSFilePromiseID")
        writeItem([
            (type: promiseID, data: Data("promise-id".utf8)),
            (type: .string, data: Data("filename.txt".utf8))
        ])

        let snapshot = ClipboardService.snapshot(from: pasteboard)
        XCTAssertFalse(snapshot.isComplete)

        XCTAssertFalse(restore(snapshot, expectedCount: pasteboard.changeCount))
        XCTAssertEqual(pasteboard.string(forType: .string), "filename.txt")
    }

    func testTransientWriteSetsMarkersAndGuardedRestoreRestoresOriginal() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x01, 0x02])
        writeItem([(type: .png, data: pngData)])

        let prepared = ClipboardService.snapshotAndSetTransientContent(
            "rewritten text",
            pasteboard: pasteboard
        )
        let transientItem = pasteboard.pasteboardItems?.first
        XCTAssertEqual(transientItem?.string(forType: .string), "rewritten text")
        XCTAssertNotNil(transientItem?.data(forType: ClipboardService.transientType))
        XCTAssertNotNil(transientItem?.data(forType: ClipboardService.autoGeneratedType))

        XCTAssertTrue(restore(prepared.snapshot, expectedCount: prepared.changeCount))
        let restoredItem = pasteboard.pasteboardItems?.first
        XCTAssertEqual(restoredItem?.data(forType: .png), pngData)
        XCTAssertNil(restoredItem?.data(forType: ClipboardService.transientType))
        XCTAssertNil(restoredItem?.data(forType: ClipboardService.autoGeneratedType))
    }

    func testGuardedRestoreSkipsWhenPasteboardChanged() {
        writeItem([(type: .png, data: Data([0x89, 0x50, 0x4E, 0x47]))])
        let prepared = ClipboardService.snapshotAndSetTransientContent(
            "rewritten text",
            pasteboard: pasteboard
        )

        pasteboard.clearContents()
        pasteboard.setString("user copied this", forType: .string)

        XCTAssertFalse(restore(prepared.snapshot, expectedCount: prepared.changeCount))
        XCTAssertEqual(pasteboard.string(forType: .string), "user copied this")
    }

    func testChainedCaptureInsidePendingRestoreAdoptsOriginalSnapshot() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x42])
        writeItem([(type: .png, data: pngData)])

        let firstPaste = ClipboardService.snapshotAndSetTransientContent(
            "first rewrite",
            pasteboard: pasteboard
        )
        let captured = captureSelectedText {
            self.pasteboard.clearContents()
            self.pasteboard.setString("second selection", forType: .string)
        }

        XCTAssertEqual(captured, "second selection")
        XCTAssertFalse(restore(firstPaste.snapshot, expectedCount: firstPaste.changeCount))
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
        XCTAssertNil(pasteboard.string(forType: .string))
    }

    func testChainedCaptureTimeoutKeepsPendingRestoreActive() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x43])
        writeItem([(type: .png, data: pngData)])

        let firstPaste = ClipboardService.snapshotAndSetTransientContent(
            "first rewrite",
            pasteboard: pasteboard
        )
        XCTAssertNil(captureSelectedText(timeout: 2) {})
        XCTAssertTrue(restore(firstPaste.snapshot, expectedCount: firstPaste.changeCount))
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    func testOverlappingTransientWritesPreserveOriginalSnapshot() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x44])
        writeItem([(type: .png, data: pngData)])

        let firstPaste = ClipboardService.snapshotAndSetTransientContent(
            "first rewrite",
            pasteboard: pasteboard
        )
        let secondPaste = ClipboardService.snapshotAndSetTransientContent(
            "second rewrite",
            pasteboard: pasteboard
        )

        XCTAssertFalse(restore(firstPaste.snapshot, expectedCount: firstPaste.changeCount))
        XCTAssertTrue(restore(secondPaste.snapshot, expectedCount: secondPaste.changeCount))
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    private func restore(_ snapshot: ClipboardSnapshot, expectedCount: Int) -> Bool {
        ClipboardService.restore(
            snapshot,
            expectedChangeCount: expectedCount,
            pasteboard: pasteboard
        )
    }

    private func captureSelectedText(
        timeout: Int = 3,
        simulateCopy: @escaping () -> Void
    ) -> String? {
        let done = expectation(description: "capture completes")
        var captured: String?

        ClipboardService.captureSelectedText(
            timeout: timeout,
            pollIntervalMicroseconds: 5_000,
            pasteboard: pasteboard,
            simulateKeyPress: simulateCopy,
            completion: { text in
                captured = text
                done.fulfill()
            }
        )

        wait(for: [done], timeout: 2)
        return captured
    }

    private func writeItem(
        _ representations: [(type: NSPasteboard.PasteboardType, data: Data)]
    ) {
        let item = NSPasteboardItem()
        for representation in representations {
            item.setData(representation.data, forType: representation.type)
        }
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))
    }
}
