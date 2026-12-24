import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// How a window comes and goes. `SpyWindow` only says that it is shown: no window
/// comes to the screen here.
final class WindowFaderTests: XCTestCase {
    private var window: SpyWindow!
    private var isCalm = false
    private lazy var fader = WindowFader(window: window) { [unowned self] in isCalm }

    override func setUp() {
        super.setUp()
        window = SpyWindow()
    }

    private func show() {
        fader.order(.above) { window.isShown = true }
    }

    private func hide() {
        fader.order(.out) { window.isShown = false }
    }

    private func wait(_ time: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(time))
    }

    /// On a busy computer that takes longer than the fade.
    private func waitUntilItIsSeen() {
        let latest = Date(timeIntervalSinceNow: 5)
        while window.alphaValue < 1, Date() < latest { wait(0.01) }
    }

    func testTheWindowFadesIn() {
        var whenOrdered: CGFloat = 1

        fader.order(.above) {
            whenOrdered = window.alphaValue
            window.isShown = true
        }

        XCTAssertEqual(whenOrdered, 0)
        XCTAssertLessThan(window.alphaValue, 1)
        waitUntilItIsSeen()
        XCTAssertEqual(window.alphaValue, 1)
    }

    func testAWindowOnTheScreenStaysAsItIs() {
        window.isShown = true

        show()

        XCTAssertEqual(window.alphaValue, 1)
    }

    func testMacOSFadesTheWindowOut() {
        window.isShown = true

        hide()

        XCTAssertFalse(window.isShown)
        XCTAssertTrue([.utilityWindow, .documentWindow].contains(window.animationBehavior))
        // The window would come back invisible.
        XCTAssertEqual(window.alphaValue, 1)
    }

    func testOnlyThisClassFadesTheWindowIn() {
        window.isShown = true
        hide()

        show()

        XCTAssertEqual(window.animationBehavior, .none)
    }

    func testWithLessMotionTheWindowComesAndGoesAtOnce() {
        isCalm = true

        show()
        XCTAssertEqual(window.alphaValue, 1)
        XCTAssertEqual(window.animationBehavior, .none)

        hide()
        XCTAssertEqual(window.animationBehavior, .none)
    }

    func testTheWindowWaitsForThePage() {
        fader.hold(atMost: 10)
        show()
        wait(WindowFader.duration + 0.1)
        XCTAssertEqual(window.alphaValue, 0)

        fader.release()

        waitUntilItIsSeen()
        XCTAssertEqual(window.alphaValue, 1)
    }

    func testTheWindowDoesNotWaitForEver() {
        fader.hold(atMost: 0.1)
        show()

        waitUntilItIsSeen()

        XCTAssertEqual(window.alphaValue, 1)
    }
}
