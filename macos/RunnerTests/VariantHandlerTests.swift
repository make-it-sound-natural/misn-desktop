import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

final class VariantHandlerTests: XCTestCase {
    private let activeBundleId = "com.example.editor"
    private var pasteboard: NSPasteboard!
    private var bubble: MockStatusBubble!

    override func setUp() {
        super.setUp()
        pasteboard = NSPasteboard.withUniqueName()
        pasteboard.clearContents()
        bubble = MockStatusBubble()
    }

    override func tearDown() {
        ClipboardService.setContent("", pasteboard: pasteboard)
        pasteboard.releaseGlobally()
        pasteboard = nil
        bubble = nil
        super.tearDown()
    }

    func testDefaultRestoreDelayIsLongerForNonTextSnapshots() {
        pasteboard.clearContents()
        pasteboard.setString("plain text", forType: .string)
        let textSnapshot = ClipboardService.snapshot(from: pasteboard)

        let pngItem = NSPasteboardItem()
        pngItem.setData(Data([0x89, 0x50, 0x4E, 0x47]), forType: .png)
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([pngItem]))
        let imageSnapshot = ClipboardService.snapshot(from: pasteboard)

        XCTAssertEqual(
            VariantHandler.defaultRestoreDelay(for: textSnapshot),
            VariantHandler.textRestoreDelaySeconds
        )
        XCTAssertEqual(
            VariantHandler.defaultRestoreDelay(for: imageSnapshot),
            VariantHandler.nonTextRestoreDelaySeconds
        )
        XCTAssertGreaterThan(
            VariantHandler.nonTextRestoreDelaySeconds,
            VariantHandler.textRestoreDelaySeconds
        )
    }

    func testPasteWritesTransientContentAndRestoresScreenshot() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x99])
        writePng(pngData)
        let handler = makeHandler()

        var pastedTextSeenAtCmdV: String?
        var sawTransientMarkerAtCmdV = false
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

        waitForDelay(0.12)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
        XCTAssertNil(pasteboard.string(forType: .string))
    }

    func testPasteSkipsRestoreWhenClipboardChangesBeforeDelay() {
        writePng(Data([0x89, 0x50, 0x4E, 0x47, 0x99]))
        let handler = makeHandler()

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

        waitForDelay(0.12)
        XCTAssertEqual(pasteboard.string(forType: .string), "newer user copy")
    }

    func testFailureDoesNotTouchClipboardAndRespectsIsShowingError() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x99])
        writePng(pngData)
        let countBefore = pasteboard.changeCount
        let handler = makeHandler()

        bubble.isShowingError = false
        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: nil,
            correctedText: nil,
            lastActiveAppBundleId: activeBundleId,
            simulateKeyPress: { _, _ in XCTFail("Must not paste on failure") },
            log: { _ in }
        ))
        waitForMainQueue()
        XCTAssertEqual(bubble.hideCallCount, 1)

        bubble.isShowingError = true
        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: nil,
            correctedText: nil,
            lastActiveAppBundleId: activeBundleId,
            simulateKeyPress: { _, _ in XCTFail("Must not paste on failure") },
            log: { _ in }
        ))
        waitForMainQueue()
        XCTAssertEqual(bubble.hideCallCount, 1)

        XCTAssertEqual(pasteboard.changeCount, countBefore)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    func testWindowChangedDoesNotTouchClipboardOrPaste() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x99])
        writePng(pngData)
        let countBefore = pasteboard.changeCount
        let handler = makeHandler()

        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            lastActiveAppBundleId: "com.example.other",
            simulateKeyPress: { _, _ in XCTFail("Must not paste on window change") },
            log: { _ in }
        ))

        waitForMainQueue()
        XCTAssertEqual(bubble.updateStateCallCount, 1)
        XCTAssertEqual(pasteboard.changeCount, countBefore)
        XCTAssertEqual(pasteboard.pasteboardItems?.first?.data(forType: .png), pngData)
    }

    /// What the window has to hear besides may come only after a paste.
    func testSaysWhetherItHasPasted() {
        let isPasted = ["com.example.other", activeBundleId].map { bundleId in
            makeHandler().handleProcessingResult(VariantHandler.ProcessingContext(
                fullContent: "variants",
                correctedText: "polished text",
                lastActiveAppBundleId: bundleId,
                simulateKeyPress: { _, _ in },
                log: { _ in }
            ))
        }

        XCTAssertEqual(isPasted, [false, true])
        waitForDelay(0.12)
    }

    private func makeHandler() -> VariantHandler {
        VariantHandler(
            pasteboard: pasteboard,
            statusBubble: bubble,
            frontmostBundleId: { [activeBundleId] in activeBundleId },
            pasteDelayMicroseconds: 0,
            restoreDelay: { _ in 0.05 }
        )
    }

    private func writePng(_ data: Data) {
        let item = NSPasteboardItem()
        item.setData(data, forType: .png)
        pasteboard.clearContents()
        XCTAssertTrue(pasteboard.writeObjects([item]))
    }

    private func waitForDelay(_ delay: TimeInterval) {
        let done = expectation(description: "delay elapsed")
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
    }

    private func waitForMainQueue() {
        let done = expectation(description: "main queue drained")
        DispatchQueue.main.async {
            done.fulfill()
        }
        wait(for: [done], timeout: 2)
    }
}
