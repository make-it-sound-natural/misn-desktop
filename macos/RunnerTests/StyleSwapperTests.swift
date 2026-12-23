import XCTest
@testable import Make_It_Sound_Natural

/// The exchange of a pasted text for another style from the bubble.
final class StyleSwapperTests: XCTestCase {
    private var replaced: [String] = []
    private var answers: [(Bool) -> Void] = []
    private var taken: [String] = []

    private let texts: [StyleTone: String] = [
        .balanced: "b", .casual: "c", .formal: "f", .concise: "s"
    ]

    private func makeSwapper() -> StyleSwapper {
        let swapper = StyleSwapper(
            replace: { text, completion in
                self.replaced.append(text)
                self.answers.append(completion)
            },
            onTaken: { tone, isReplaced in
                self.taken.append("\(tone.rawValue) \(isReplaced)")
            }
        )
        swapper.start(texts, current: .balanced)
        return swapper
    }

    private func answer(_ isReplaced: Bool) {
        answers.removeFirst()(isReplaced)
    }

    func testTakesAnotherStyle() {
        let swapper = makeSwapper()

        swapper.take(.formal)
        answer(true)

        XCTAssertEqual(replaced, ["f"])
        XCTAssertEqual(taken, ["Formal true"])
    }

    func testTheStyleThatStandsThereIsNotPastedAgain() {
        let swapper = makeSwapper()

        swapper.take(.balanced)

        XCTAssertTrue(replaced.isEmpty)
    }

    func testOfSeveralQuickKeysTheLastOneCounts() {
        let swapper = makeSwapper()

        swapper.take(.casual)
        swapper.take(.formal)
        swapper.take(.concise)
        answer(true)
        answer(true)

        XCTAssertEqual(replaced, ["c", "s"])
        XCTAssertEqual(taken, ["Casual true", "Concise true"])
    }

    func testARefusalEndsTheExchange() {
        let swapper = makeSwapper()

        swapper.take(.casual)
        swapper.take(.formal)
        answer(false)

        XCTAssertEqual(replaced, ["c"])
        XCTAssertEqual(taken, ["Casual false"])
    }

    func testTheEndOfAnOldExchangeDoesNotTouchTheNewPaste() {
        let swapper = makeSwapper()
        swapper.take(.casual)

        swapper.start(texts, current: .balanced)
        answer(true)
        swapper.take(.casual)

        XCTAssertTrue(taken.isEmpty)
        XCTAssertEqual(replaced, ["c", "c"])
    }

    func testNobodyHearsOfAnExchangeThatWasStopped() {
        let swapper = makeSwapper()
        swapper.take(.casual)
        swapper.take(.formal)

        swapper.stop()
        answer(false)

        XCTAssertTrue(taken.isEmpty)
        XCTAssertEqual(replaced, ["c"])
    }

    func testAStyleWithoutATextDoesNothing() {
        let swapper = makeSwapper()
        swapper.start([.balanced: "b"], current: .balanced)

        swapper.take(.formal)

        XCTAssertTrue(replaced.isEmpty)
    }
}
