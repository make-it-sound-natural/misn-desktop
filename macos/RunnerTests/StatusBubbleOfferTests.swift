import XCTest
@testable import Make_It_Sound_Natural

/// When ⌥1 to ⌥4 belong to the bubble. The panel stays off the screen here.
final class StatusBubbleOfferTests: XCTestCase {
    private let bubble = StatusBubble.shared
    private var visible: [Bool] = []
    private var presented = 0
    /// The tests run beside each other in several apps, and each of them can
    /// come to the front. The bubble must hear only of what a test tells it.
    private let center = NotificationCenter()
    private let realCenter = StatusBubble.shared.workspaceCenter

    override func setUp() {
        super.setUp()
        bubble.workspaceCenter = center
        keepOffScreen(bubble) { [weak self] in self?.presented += 1 }
    }

    override func tearDown() {
        bubble.hide()
        bubble.workspaceCenter = realCenter
        super.tearDown()
    }

    private func succeed(with words: BubbleWords) {
        bubble.updateState(.success(words))
        let isDrawn = expectation(description: "the main queue is empty")
        DispatchQueue.main.async { isDrawn.fulfill() }
        wait(for: [isDrawn], timeout: 1)
    }

    private var styles: BubbleWords {
        .styles(StyleOffer(
            current: .balanced,
            names: BubbleTexts().styles,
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

    func testRunsOnlyWhileItTurnsOnTheScreen() {
        XCTAssertFalse(bubble.isRunning)

        bubble.show(at: .zero, state: .processing)
        XCTAssertTrue(bubble.isRunning)

        bubble.hide()
        XCTAssertFalse(bubble.isRunning)

        bubble.show(at: .zero, state: .error(.notEditable))
        XCTAssertFalse(bubble.isRunning)
    }

    // MARK: - Another app

    private func tell(_ name: Notification.Name, app: NSRunningApplication? = nil) {
        center.post(
            name: name,
            object: NSWorkspace.shared,
            userInfo: app.map { [NSWorkspace.applicationUserInfoKey: $0] }
        )
    }

    /// There ⌥1 to ⌥4 have to type their characters.
    func testAnotherAppInFrontEndsTheOffer() throws {
        let front = NSRunningApplication.current
        let other = try XCTUnwrap(NSWorkspace.shared.runningApplications.first {
            $0.processIdentifier != front.processIdentifier
        })
        let appInFront = bubble.appInFront
        bubble.appInFront = { front.processIdentifier }
        addTeardownBlock { [bubble] in bubble.appInFront = appInFront }
        succeed(with: styles)

        tell(NSWorkspace.didActivateApplicationNotification, app: front)
        XCTAssertEqual(visible, [true])

        tell(NSWorkspace.didActivateApplicationNotification, app: other)
        XCTAssertEqual(visible, [true, false])
        XCTAssertNil(bubble.shownOffer)
        XCTAssertTrue(bubble.offerObservers.isEmpty)
    }

    func testHearsOfOtherAppsFromMacOS() {
        XCTAssertTrue(realCenter === NSWorkspace.shared.notificationCenter)
    }

    func testAnotherSpaceEndsTheOffer() {
        succeed(with: styles)

        tell(NSWorkspace.activeSpaceDidChangeNotification)

        XCTAssertEqual(visible, [true, false])
    }

    // MARK: - A late result

    /// The user has copied a context while the text was being rewritten. That
    /// message has gone when the result comes.
    func testAResultBringsBackABubbleThatHasGone() {
        bubble.show(at: .zero)
        bubble.hide()
        XCTAssertFalse(bubble.isShown)

        succeed(with: styles)

        XCTAssertEqual(presented, 2)
        XCTAssertTrue(bubble.isShown)
        XCTAssertEqual(visible, [true])
    }

    func testAShownBubbleDoesNotAppearASecondTime() {
        bubble.show(at: .zero)

        succeed(with: styles)

        XCTAssertEqual(presented, 1)
    }

    func testTheMainWindowStaysHiddenWithTheApp() {
        XCTAssertFalse(bubble.canHide)
    }

    // MARK: - The side

    /// The words of the styles are wide and open to the left near the edge of
    /// the screen. The short word that follows would fit on the right.
    func testThePillStaysOnItsSideWhileItsWordsChange() throws {
        let area = try XCTUnwrap(NSScreen.main).visibleFrame
        let room: CGFloat = 120
        let edge = area.maxX - BubbleView.disc - 2 * bubble.cursorOffset - room
        bubble.show(at: NSPoint(x: edge, y: area.midY))
        succeed(with: styles)
        XCTAssertEqual(bubble.opensLeft, true)

        succeed(with: .text("OK"))
        XCTAssertEqual(bubble.opensLeft, true)

        bubble.show(at: NSPoint(x: edge, y: area.midY))
        succeed(with: .text("OK"))
        XCTAssertEqual(bubble.opensLeft, false)
    }

    func testThePillChangesTheSideWhenTheNewWordsNeedMoreRoom() throws {
        let area = try XCTUnwrap(NSScreen.main).visibleFrame
        let room: CGFloat = 120
        let edge = area.maxX - BubbleView.disc - 2 * bubble.cursorOffset - room
        bubble.show(at: NSPoint(x: edge, y: area.midY))
        succeed(with: .text("OK"))
        XCTAssertEqual(bubble.opensLeft, false)

        succeed(with: styles)
        XCTAssertEqual(bubble.opensLeft, true)
    }
}
