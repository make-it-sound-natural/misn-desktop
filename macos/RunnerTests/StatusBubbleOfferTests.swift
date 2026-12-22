import XCTest
@testable import Make_It_Sound_Natural

/// When ⌥1 to ⌥4 belong to the bubble. The panel stays off the screen here.
final class StatusBubbleOfferTests: XCTestCase {
    private let bubble = StatusBubble.shared
    private var visible: [Bool] = []

    override func tearDown() {
        bubble.hide()
        super.tearDown()
    }

    private func succeed(with words: BubbleWords) {
        bubble.offer(words)
        bubble.updateState(.success)
        let isDrawn = expectation(description: "the main queue is empty")
        DispatchQueue.main.async { isDrawn.fulfill() }
        wait(for: [isDrawn], timeout: 1)
    }

    private var styles: BubbleWords {
        .styles(StyleOffer(
            current: .balanced,
            names: [:],
            onPick: { _ in },
            onVisible: { [weak self] in self?.visible.append($0) }
        ))
    }

    func testTheKeysWorkOnlyWhileTheStylesAreOnScreen() {
        succeed(with: styles)
        XCTAssertEqual(visible, [true])

        bubble.hide()
        XCTAssertEqual(visible, [true, false])
    }

    func testARefusedExchangeTakesTheKeysAway() {
        succeed(with: styles)

        succeed(with: .text("Copied"))

        XCTAssertEqual(visible, [true, false])
        XCTAssertNil(bubble.shownOffer)
    }

    func testRemembersTheChosenStyle() {
        succeed(with: styles)

        bubble.select(.formal)

        XCTAssertEqual(bubble.shownOffer?.current, .formal)
        XCTAssertEqual(visible, [true])
    }
}
