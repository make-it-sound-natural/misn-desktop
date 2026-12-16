import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

final class ClipboardServiceTests: XCTestCase {
    private var pasteboard: NSPasteboard!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
    }

    override func tearDown() {
        pasteboard.releaseGlobally()
        pasteboard = nil
        super.tearDown()
    }

    func testCaptureSelectedTextPreservesPngAndTiffScreenshot() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
        let tiffData = Data([0x49, 0x49, 0x2A, 0x00, 0x08, 0x00, 0x00, 0x00])
        writeItem([(type: .png, data: pngData), (type: .tiff, data: tiffData)])

        let done = expectation(description: "capture completes")
        var capturedText: String?

        ClipboardService.captureSelectedText(
            timeout: 3,
            pollIntervalMicroseconds: 5_000,
            pasteboard: pasteboard,
            simulateKeyPress: {
                self.pasteboard.clearContents()
                self.pasteboard.setString("selected text", forType: .string)
            },
            completion: { result in
                capturedText = result.text
                done.fulfill()
            }
        )

        wait(for: [done], timeout: 2)
        XCTAssertEqual(capturedText, "selected text")
        XCTAssertNil(pasteboard.string(forType: .string))

        let items = pasteboard.pasteboardItems ?? []
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items.first?.data(forType: .png), pngData)
        XCTAssertEqual(items.first?.data(forType: .tiff), tiffData)
    }

    func testCaptureSelectedTextPreservesRichTextAndPlainTextInOrder() {
        let rtfData = Data("{\\rtf1\\ansi Hello}".utf8)
        let plainData = Data("Hello".utf8)
        writeItem([(type: .rtf, data: rtfData), (type: .string, data: plainData)])
        let expectedTypes = pasteboard.pasteboardItems?.first?.types ?? []

        let done = expectation(description: "capture completes")
        var capturedText: String?

        ClipboardService.captureSelectedText(
            timeout: 3,
            pollIntervalMicroseconds: 5_000,
            pasteboard: pasteboard,
            simulateKeyPress: {
                self.pasteboard.clearContents()
                self.pasteboard.setString("newly selected", forType: .string)
            },
            completion: { result in
                capturedText = result.text
                done.fulfill()
            }
        )

        wait(for: [done], timeout: 2)
        XCTAssertEqual(capturedText, "newly selected")

        let item = pasteboard.pasteboardItems?.first
        XCTAssertEqual(item?.types, expectedTypes)
        if let rtfIndex = item?.types.firstIndex(of: .rtf),
           let stringIndex = item?.types.firstIndex(of: .string) {
            XCTAssertLessThan(rtfIndex, stringIndex)
        } else {
            XCTFail("Expected both .rtf and .string types to be restored")
        }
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

        let done = expectation(description: "capture completes")
        var capturedText: String?

        ClipboardService.captureSelectedText(
            timeout: 3,
            pollIntervalMicroseconds: 5_000,
            pasteboard: pasteboard,
            simulateKeyPress: {
                self.pasteboard.clearContents()
                self.pasteboard.setString("copied selection", forType: .string)
            },
            completion: { result in
                capturedText = result.text
                done.fulfill()
            }
        )

        wait(for: [done], timeout: 2)
        XCTAssertEqual(capturedText, "copied selection")

        let items = pasteboard.pasteboardItems ?? []
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].data(forType: .fileURL), firstURL)
        XCTAssertEqual(items[1].data(forType: .fileURL), secondURL)
    }

    func testCaptureSelectedTextPreservesEmptyClipboard() {
        pasteboard.clearContents()

        let done = expectation(description: "capture completes")
        var capturedText: String?

        ClipboardService.captureSelectedText(
            timeout: 3,
            pollIntervalMicroseconds: 5_000,
            pasteboard: pasteboard,
            simulateKeyPress: {
                self.pasteboard.clearContents()
                self.pasteboard.setString("copied", forType: .string)
            },
            completion: { result in
                capturedText = result.text
                done.fulfill()
            }
        )

        wait(for: [done], timeout: 2)
        XCTAssertEqual(capturedText, "copied")
        XCTAssertTrue((pasteboard.pasteboardItems ?? []).isEmpty)
    }

    func testCaptureSelectedTextTimeoutLeavesPasteboardUntouched() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47])
        writeItem([(type: .png, data: pngData)])
        let changeCountBefore = pasteboard.changeCount

        let done = expectation(description: "capture times out")
        var capturedText: String? = "sentinel"

        ClipboardService.captureSelectedText(
            timeout: 2,
            pollIntervalMicroseconds: 5_000,
            pasteboard: pasteboard,
            simulateKeyPress: {},
            completion: { result in
                capturedText = result.text
                done.fulfill()
            }
        )

        wait(for: [done], timeout: 2)
        XCTAssertNil(capturedText)
        XCTAssertEqual(pasteboard.changeCount, changeCountBefore)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    func testSnapshotSkipsPromisedFileTypesAndRespectsByteCap() {
        let promisedType = NSPasteboard.PasteboardType(
            "com.apple.pasteboard.promised-file-url"
        )
        let metadataType = NSPasteboard.PasteboardType(
            "com.apple.NSFilePromiseItemMetaData"
        )
        let hugeTiff = Data(repeating: 0xAA, count: 64)
        let smallPng = Data([0x89, 0x50, 0x4E, 0x47])

        writeItem([
            (type: promisedType, data: Data("file:///promised".utf8)),
            (type: metadataType, data: Data("meta".utf8)),
            (type: .tiff, data: hugeTiff),
            (type: .png, data: smallPng)
        ])

        let snapshot = ClipboardService.snapshot(from: pasteboard, maxBytes: 16)
        XCTAssertEqual(snapshot.items.count, 1)

        let types = snapshot.items[0].representations.map(\.type)
        XCTAssertEqual(types, [.png])
        XCTAssertEqual(snapshot.items[0].representations[0].data, smallPng)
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
        XCTAssertNotNil(
            transientItem?.data(forType: ClipboardService.autoGeneratedType)
        )

        let restored = ClipboardService.restore(
            prepared.snapshot,
            expectedChangeCount: prepared.changeCount,
            pasteboard: pasteboard
        )
        XCTAssertTrue(restored)

        let restoredItem = pasteboard.pasteboardItems?.first
        XCTAssertEqual(restoredItem?.data(forType: .png), pngData)
        XCTAssertNil(restoredItem?.data(forType: ClipboardService.transientType))
        XCTAssertNil(
            restoredItem?.data(forType: ClipboardService.autoGeneratedType)
        )
    }

    func testGuardedRestoreSkipsWhenPasteboardChanged() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47])
        writeItem([(type: .png, data: pngData)])

        let prepared = ClipboardService.snapshotAndSetTransientContent(
            "rewritten text",
            pasteboard: pasteboard
        )

        // Simulate the user copying something else before restore runs.
        pasteboard.clearContents()
        pasteboard.setString("user copied this", forType: .string)

        let restored = ClipboardService.restore(
            prepared.snapshot,
            expectedChangeCount: prepared.changeCount,
            pasteboard: pasteboard
        )

        XCTAssertFalse(restored)
        XCTAssertEqual(pasteboard.string(forType: .string), "user copied this")
        XCTAssertNil(pasteboard.pasteboardItems?.first?.data(forType: .png))
    }

    func testVariantHandlerPasteRestoresScreenshotAndSkipsOnConcurrentCopy() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x99])
        let activeBundleId = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let handler = VariantHandler(
            pasteboard: pasteboard,
            statusBubble: MockStatusBubble(),
            pasteDelayMicroseconds: 0,
            restoreDelaySeconds: 0.05
        )

        // 1. Successful paste preserves transient markers during Cmd+V and restores PNG.
        writeItem([(type: .png, data: pngData)])
        var pastedTextSeenAtCmdV: String?
        var sawTransientMarkerAtCmdV = false
        let pasteDone = expectation(description: "paste restore completes")

        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            lastActiveAppBundleId: activeBundleId,
            simulateKeyPress: { _, _ in
                pastedTextSeenAtCmdV = self.pasteboard.string(forType: .string)
                let item = self.pasteboard.pasteboardItems?.first
                sawTransientMarkerAtCmdV =
                    item?.data(forType: ClipboardService.transientType) != nil
            },
            log: { _ in }
        ))

        XCTAssertEqual(pastedTextSeenAtCmdV, "polished text")
        XCTAssertTrue(sawTransientMarkerAtCmdV)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            pasteDone.fulfill()
        }
        wait(for: [pasteDone], timeout: 2)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
        XCTAssertNil(pasteboard.string(forType: .string))

        // 2. Concurrent copy before restore delay prevents overwriting the new copy.
        writeItem([(type: .png, data: pngData)])
        let concurrentDone = expectation(description: "concurrent copy kept")

        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            lastActiveAppBundleId: activeBundleId,
            simulateKeyPress: { _, _ in
                self.pasteboard.clearContents()
                self.pasteboard.setString("newer user copy", forType: .string)
            },
            log: { _ in }
        ))

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            concurrentDone.fulfill()
        }
        wait(for: [concurrentDone], timeout: 2)
        XCTAssertEqual(pasteboard.string(forType: .string), "newer user copy")

        // 3. Failure and window-changed routes leave the clipboard untouched.
        writeItem([(type: .png, data: pngData)])
        let countBeforeFailure = pasteboard.changeCount

        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: nil,
            correctedText: nil,
            lastActiveAppBundleId: activeBundleId,
            simulateKeyPress: { _, _ in XCTFail("Must not paste on failure") },
            log: { _ in }
        ))
        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            lastActiveAppBundleId: "com.example.definitely.not.frontmost",
            simulateKeyPress: { _, _ in XCTFail("Must not paste on window change") },
            log: { _ in }
        ))

        XCTAssertEqual(pasteboard.changeCount, countBeforeFailure)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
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
