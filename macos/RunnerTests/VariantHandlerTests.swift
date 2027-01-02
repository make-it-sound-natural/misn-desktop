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
            words: .nothing,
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

    func testTheBubbleOffersTheStylesAfterThePaste() {
        let words = BubbleWords.styles(StyleOffer(
            current: .formal,
            names: [.balanced: "Balanced", .formal: "Formal"],
            onPick: { _ in },
            onVisible: { _ in }
        ))

        makeHandler().handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            words: words,
            lastActiveAppBundleId: activeBundleId,
            simulateKeyPress: { _, _ in },
            log: { _ in }
        ))

        waitForDelay(0.12)
        XCTAssertEqual(bubble.updatedState, .success(words))
    }

    func testPasteSkipsRestoreWhenClipboardChangesBeforeDelay() {
        writePng(Data([0x89, 0x50, 0x4E, 0x47, 0x99]))
        let handler = makeHandler()

        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            words: .nothing,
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

    func testWindowChangedDoesNotTouchClipboardOrPaste() {
        let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x99])
        writePng(pngData)
        let countBefore = pasteboard.changeCount
        let handler = makeHandler()

        handler.handleProcessingResult(VariantHandler.ProcessingContext(
            fullContent: "variants",
            correctedText: "polished text",
            words: .nothing,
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
            var isPasted = false
            makeHandler().handleProcessingResult(VariantHandler.ProcessingContext(
                fullContent: "variants",
                correctedText: "polished text",
                words: .nothing,
                lastActiveAppBundleId: bundleId,
                simulateKeyPress: { _, _ in },
                log: { _ in },
                onPasted: { isPasted = true }
            ))
            return isPasted
        }

        XCTAssertEqual(isPasted, [false, true])
        waitForDelay(0.12)
    }

    /// The pause before ⌘V must not hold up our window, and what happens in it
    /// can make the paste wrong.
    func testWaitsForThePasteWithoutBlocking() {
        enum Change: CaseIterable { case nothing, newRun, otherApp, copiedText, copyInProgress }
        for change in Change.allCases {
            pasteboard.clearContents()
            pasteboard.setString("before", forType: .string)
            var isCurrent = true
            var front = activeBundleId
            var pasted: [String?] = []
            var resume: (() -> Void)?
            let before = bubble.updateStateCallCount

            makeHandler(front: { front }, wait: { resume = $1 }).handleProcessingResult(
                VariantHandler.ProcessingContext(
                    fullContent: "variants",
                    correctedText: "polished text",
                    words: .nothing,
                    lastActiveAppBundleId: activeBundleId,
                    simulateKeyPress: { _, _ in
                        pasted.append(self.pasteboard.string(forType: .string))
                    },
                    log: { _ in },
                    isCurrent: { isCurrent }
                )
            )
            XCTAssertTrue(pasted.isEmpty, "\(change)")
            switch change {
            case .nothing: break
            case .newRun: isCurrent = false
            case .otherApp: front = "com.example.other"
            case .copiedText: ClipboardService.setContent("newer", pasteboard: pasteboard)
            case .copyInProgress:
                ClipboardService.captureSelectedText(
                    timeout: 2, pasteboard: pasteboard, simulateKeyPress: {}, completion: { _ in }
                )
            }
            waitForMainQueue()
            resume?()
            waitForMainQueue()

            XCTAssertEqual(pasted, change == .nothing ? ["polished text"] : [], "\(change)")
            let restored = change == .copiedText ? "newer" : "before"
            wait(for: [expectation(for: NSPredicate { _, _ in
                self.pasteboard.string(forType: .string) == restored
            }, evaluatedWith: nil)], timeout: 3)
            // The bubble belongs to the newer run by then.
            XCTAssertEqual(
                bubble.updateStateCallCount - before, change == .newRun ? 0 : 1, "\(change)"
            )
        }
    }

    private func makeHandler(
        front: (() -> String?)? = nil, wait: DelayedCall.Wait? = nil
    ) -> VariantHandler {
        VariantHandler(
            pasteboard: pasteboard,
            statusBubble: bubble,
            frontmostBundleId: front ?? { [activeBundleId] in activeBundleId },
            pasteDelayMicroseconds: wait == nil ? 0 : 1,
            wait: wait ?? { $1() },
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
