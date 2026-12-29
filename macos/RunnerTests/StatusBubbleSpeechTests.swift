import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// What VoiceOver hears of the bubble. The panel stays off the screen here.
final class StatusBubbleSpeechTests: XCTestCase {
    private let bubble = StatusBubble.shared
    private var spoken: [String] = []
    private var visible: [Bool] = []
    private var isOwnWindowInFront: (() -> Bool)!

    override func setUp() {
        super.setUp()
        // The bubble of the last test may still be opening.
        bubble.bubbleView.reset()
        isOwnWindowInFront = bubble.isOwnWindowInFront
        keepOffScreen(bubble)
        bubble.announce = { [weak self] in self?.spoken.append($0) }
        bubble.texts = BubbleTexts(["Formal": "Formell", "auth": "Falscher Schlüssel"])
    }

    override func tearDown() {
        bubble.hide()
        bubble.isCopying = false
        bubble.texts = BubbleTexts()
        bubble.announce = { _ in }
        bubble.isOwnWindowInFront = isOwnWindowInFront
        super.tearDown()
    }

    private func show(_ state: StatusBubble.State) {
        bubble.updateState(state)
        drainMainQueue()
    }

    private func offerStyles() {
        show(.success(.styles(StyleOffer(
            current: .balanced,
            names: bubble.texts.styles,
            onPick: { _ in },
            onVisible: { [weak self] in self?.visible.append($0) }
        ))))
    }

    private var label: String? { bubble.bubbleView.accessibilityLabel() }

    func testARunHasANameButIsNotAnnounced() {
        show(.processing)
        XCTAssertEqual(label, "Rewriting")

        bubble.isCopying = true
        show(.processing)
        XCTAssertEqual(label, "Copying")
        XCTAssertTrue(spoken.isEmpty)
    }

    /// VoiceOver passes over a view that is no element of its own.
    func testTheBubbleItselfHasTheName() {
        XCTAssertTrue(bubble.bubbleView.isAccessibilityElement())
        XCTAssertEqual(bubble.bubbleView.accessibilityRole(), .group)
    }

    func testTheEndIsAnnounced() {
        offerStyles()
        show(.cancelled)
        show(.error(.auth))

        XCTAssertEqual(
            spoken, ["Balanced", "Window changed", "Falscher Schlüssel"]
        )
        XCTAssertEqual(label, "Falscher Schlüssel")
    }

    func testAnotherStyleIsAnnounced() {
        offerStyles()

        bubble.select(.formal)

        XCTAssertEqual(spoken, ["Balanced", "Formell"])
    }

    func testEveryReasonHasAWord() {
        let texts = BubbleTexts()

        XCTAssertEqual(texts.word(for: .setup), "Set up a provider")
        XCTAssertEqual(texts.word(for: .language), "Choose a target language")
        XCTAssertEqual(texts.word(for: .auth), "Key rejected")
        XCTAssertEqual(texts.word(for: .offline), "No connection")
        XCTAssertEqual(texts.word(for: .network), "Error")
        XCTAssertEqual(
            texts.word(for: .notEditable), "Cursor is not in an editable field"
        )
        XCTAssertEqual(texts.word(for: .limit), "Error")
    }

    // MARK: - Our own window

    func testOverOurOwnWindowThereIsNothingToChoose() {
        bubble.isOwnWindowInFront = { true }

        offerStyles()

        XCTAssertTrue(visible.isEmpty)
        XCTAssertEqual(bubble.containerView.frame.width, BubbleView.disc)
    }

    func testTheStylesGoWhenOurWindowComes() {
        offerStyles()

        bubble.ownAppCameToFront()

        XCTAssertEqual(visible, [true, false])
        XCTAssertNil(bubble.dismissTimer)
    }

    func testAnErrorStaysWhenOurWindowComes() {
        show(.error(.other))

        bubble.ownAppCameToFront()

        XCTAssertNotNil(bubble.dismissTimer)
    }
}
