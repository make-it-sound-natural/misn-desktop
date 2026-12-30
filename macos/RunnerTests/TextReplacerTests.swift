import Cocoa
import XCTest

@testable import Make_It_Sound_Natural

/// Covers the contract around the Cmd+Z path.
///
/// Two rules matter: `completion` fires exactly once on every route, and no
/// route that reports `false` may reach the keystroke simulation — a stray
/// undo lands in a document this app did not write.
final class TextReplacerTests: XCTestCase {

    /// The test host is itself a running application, so its own bundle id is
    /// the one value guaranteed to resolve to an `NSRunningApplication`.
    private var ownBundleId: String {
        Bundle.main.bundleIdentifier ?? "com.apple.dt.xctest.tool"
    }

    private func makeReplacer(
        verifyPaste: @escaping TextReplacer.PasteVerifier,
        performReplacement: @escaping TextReplacer.Replacer,
        lookAtPaste: @escaping TextReplacer.PasteLook = { _, _ in .unknown },
        activate: @escaping TextReplacer.Activator = { _ in },
        comeBack: @escaping TextReplacer.Return = { _ in },
        recordWait: @escaping (String) -> Void = { _ in }
    ) -> TextReplacer {
        TextReplacer(
            verifyPaste: verifyPaste,
            performReplacement: performReplacement,
            lookAtPaste: lookAtPaste,
            activate: activate,
            comeBack: comeBack,
            waitForForeground: { _ in recordWait("waitForForeground") },
            waitForOptionKey: { recordWait("waitForOptionKey") }
        )
    }

    private func run(
        bundleId: String?,
        previouslyPasted: String?,
        verifierResult: Bool = true,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> (replaced: Bool, replacementCalls: [String]) {
        var replacementCalls: [String] = []
        let replacer = makeReplacer(
            verifyPaste: { _, _ in verifierResult },
            performReplacement: { replacementCalls.append($0) }
        )

        var results: [Bool] = []
        let done = expectation(description: "completion")
        done.expectedFulfillmentCount = 1
        // A second call would over-fulfil and fail the test.
        done.assertForOverFulfill = true

        replacer.replaceTextInOriginalApp(
            "replacement",
            lastActiveAppBundleId: bundleId,
            previouslyPastedText: previouslyPasted
        ) { replaced in
            results.append(replaced)
            done.fulfill()
        }

        wait(for: [done], timeout: 5)
        XCTAssertEqual(results.count, 1, "completion must fire once", file: file, line: line)
        return (results.first ?? false, replacementCalls)
    }

    func testNoTrackedAppSkipsAndReports() {
        let outcome = run(bundleId: nil, previouslyPasted: "hello")

        XCTAssertFalse(outcome.replaced)
        XCTAssertTrue(outcome.replacementCalls.isEmpty, "must not send Cmd+Z")
    }

    func testNothingPastedByUsSkipsAndReports() {
        let outcome = run(bundleId: ownBundleId, previouslyPasted: nil)

        XCTAssertFalse(outcome.replaced)
        XCTAssertTrue(outcome.replacementCalls.isEmpty)
    }

    func testEmptyPreviousPasteSkipsAndReports() {
        let outcome = run(bundleId: ownBundleId, previouslyPasted: "")

        XCTAssertFalse(outcome.replaced)
        XCTAssertTrue(outcome.replacementCalls.isEmpty)
    }

    func testAppNoLongerRunningSkipsAndReports() {
        let outcome = run(
            bundleId: "com.example.definitely.not.running",
            previouslyPasted: "hello"
        )

        XCTAssertFalse(outcome.replaced)
        XCTAssertTrue(outcome.replacementCalls.isEmpty)
    }

    func testFailedVerificationSkipsAndReports() {
        // The user typed since our paste: undoing would eat their edit.
        let outcome = run(
            bundleId: ownBundleId,
            previouslyPasted: "hello",
            verifierResult: false
        )

        XCTAssertFalse(outcome.replaced)
        XCTAssertTrue(outcome.replacementCalls.isEmpty)
    }

    func testVerifiedPasteIsReplacedOnce() {
        let outcome = run(
            bundleId: ownBundleId,
            previouslyPasted: "hello",
            verifierResult: true
        )

        XCTAssertTrue(outcome.replaced)
        XCTAssertEqual(outcome.replacementCalls, ["replacement"])
    }

    // MARK: - A newer run

    /// The verification takes a while. Then the user presses the shortcut again
    /// or takes another style.
    private func replaceTwice(
        _ next: @escaping (TextReplacer) -> Void
    ) -> (first: Bool?, sent: [String]) {
        var sent: [String] = []
        var replacer: TextReplacer?
        var isFirst = true
        let made = makeReplacer(
            verifyPaste: { _, _ in
                DispatchQueue.main.sync {
                    guard isFirst, let replacer else { return }
                    isFirst = false
                    next(replacer)
                }
                return true
            },
            performReplacement: { sent.append($0) }
        )
        replacer = made
        var first: Bool?
        let done = expectation(description: "the first one has ended")
        made.replaceTextInOriginalApp(
            "first",
            lastActiveAppBundleId: ownBundleId,
            previouslyPastedText: "hello",
            source: .bubble
        ) {
            first = $0
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return (first, sent)
    }

    func testANewRunStopsAReplacementThatHasSentNothingYet() {
        let outcome = replaceTwice { $0.cancel() }

        XCTAssertEqual(outcome.first, false)
        XCTAssertTrue(outcome.sent.isEmpty, "must not send Cmd+Z")
    }

    func testOfTwoReplacementsOnlyTheNewestSendsKeys() {
        let done = expectation(description: "the second one has ended")

        let outcome = replaceTwice {
            $0.replaceTextInOriginalApp(
                "second",
                lastActiveAppBundleId: self.ownBundleId,
                previouslyPastedText: "hello",
                source: .bubble
            ) { isReplaced in
                XCTAssertTrue(isReplaced)
                done.fulfill()
            }
        }
        wait(for: [done], timeout: 5)

        XCTAssertEqual(outcome.first, false)
        XCTAssertEqual(outcome.sent.filter { $0 == "first" }, [])
    }

    // MARK: - Our window is in front

    /// Takes a style and writes down what happens one after the other.
    /// - Parameters:
    ///   - state: what the other app tells of our paste while it is behind.
    ///   - isIntactInFront: what the full check says then.
    ///   - isCancelled: whether a new run begins while we look at the app.
    private func apply(
        _ state: PasteState,
        isIntactInFront: Bool = true,
        isCancelled: Bool = false,
        source: TextReplacer.Source = .window
    ) -> (steps: [String], isReplaced: Bool?) {
        var steps: [String] = []
        var replacer: TextReplacer?
        let made = makeReplacer(
            verifyPaste: { _, _ in
                steps.append("check")
                return isIntactInFront
            },
            performReplacement: { _ in steps.append("replace") },
            lookAtPaste: { _, _ in
                XCTAssertFalse(Thread.isMainThread, "The other app may hang")
                steps.append("look")
                if isCancelled { DispatchQueue.main.sync { replacer?.cancel() } }
                return state
            },
            activate: { _ in steps.append("activate") },
            recordWait: { steps.append($0) }
        )
        replacer = made
        var isReplaced: Bool?
        let done = expectation(description: "completion")
        made.replaceTextInOriginalApp(
            "replacement",
            lastActiveAppBundleId: ownBundleId,
            previouslyPastedText: "hello",
            source: source
        ) {
            isReplaced = $0
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return (steps, isReplaced)
    }

    func testAChangedPasteLeavesOurWindowInFront() {
        let outcome = apply(.changed)

        XCTAssertEqual(outcome.steps, ["look"])
        XCTAssertEqual(outcome.isReplaced, false)
    }

    /// Only the check in front allows Cmd+Z, whatever the app has told before.
    func testTheCheckInFrontHasTheLastWord() {
        for state in [PasteState.intact, .unknown] {
            for isIntact in [true, false] {
                let outcome = apply(state, isIntactInFront: isIntact)

                XCTAssertEqual(
                    outcome.steps,
                    ["look", "activate", "waitForForeground", "waitForOptionKey", "check"]
                        + (isIntact ? ["replace"] : []),
                    "\(state)"
                )
                XCTAssertEqual(outcome.isReplaced, isIntact, "\(state)")
            }
        }
    }

    /// Takes a style when the text is seen to be changed only in front.
    /// - Parameter isCancelled: whether a new run begins during that check.
    /// - Returns: how often our window has come back.
    private func returnsAfterARefusal(
        isIntact: Bool = false,
        isCancelled: Bool = false,
        source: TextReplacer.Source = .window
    ) -> Int {
        var returns = 0
        var replacer: TextReplacer?
        let made = makeReplacer(
            verifyPaste: { _, _ in
                if isCancelled { DispatchQueue.main.sync { replacer?.cancel() } }
                return isIntact
            },
            performReplacement: { _ in },
            lookAtPaste: { _, _ in .unknown },
            activate: { _ in },
            comeBack: { _ in
                XCTAssertTrue(Thread.isMainThread)
                returns += 1
            }
        )
        replacer = made
        let done = expectation(description: "completion")
        made.replaceTextInOriginalApp(
            "replacement",
            lastActiveAppBundleId: ownBundleId,
            previouslyPastedText: "hello",
            source: source
        ) { _ in done.fulfill() }
        wait(for: [done], timeout: 5)
        return returns
    }

    /// It says that the text is on the clipboard. Notes tells only in front
    /// what stands before the caret.
    func testOurWindowComesBackWhenTheCheckInFrontRefuses() {
        XCTAssertEqual(returnsAfterARefusal(), 1)
    }

    func testTheOtherAppStaysInFrontOtherwise() {
        XCTAssertEqual(returnsAfterARefusal(isIntact: true), 0)
        XCTAssertEqual(returnsAfterARefusal(isCancelled: true), 0)
        XCTAssertEqual(returnsAfterARefusal(source: .bubble), 0)
    }

    /// The new run copies the text of the app that is in front now.
    func testANewRunKeepsTheOtherAppBehind() {
        let outcome = apply(.intact, isCancelled: true)

        XCTAssertEqual(outcome.steps, ["look"])
        XCTAssertEqual(outcome.isReplaced, false)
    }

    /// The other app is in front then.
    func testAStyleFromTheBubbleNeedsNoLookFromBehind() {
        let outcome = apply(.changed, source: .bubble)

        XCTAssertEqual(outcome.steps, ["waitForOptionKey", "check", "replace"])
        XCTAssertEqual(outcome.isReplaced, true)
    }
}
