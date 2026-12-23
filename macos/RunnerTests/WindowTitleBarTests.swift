import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// The window without a visible title bar: where its buttons stand and what
/// gets the clicks. No window comes to the screen here.
final class WindowTitleBarTests: XCTestCase {
    private let frame = NSRect(x: 0, y: 0, width: 1180, height: 720)

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: frame,
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
        WindowTitleBar.clear(window)
        window.setFrame(frame, display: false)
        return window
    }

    /// The three buttons, measured from the top left corner.
    private func buttons(of window: NSWindow) throws -> [NSRect] {
        window.contentView?.superview?.layoutSubtreeIfNeeded()
        let kinds: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        return try kinds.map { kind in
            let button = try XCTUnwrap(window.standardWindowButton(kind))
            var place = button.convert(button.bounds, to: nil)
            place.origin.y = window.frame.height - place.maxY
            return place
        }
    }

    func testThePageReachesTheTopEdge() throws {
        let window = makeWindow()

        XCTAssertEqual(window.contentView?.frame.size, frame.size)
        XCTAssertTrue(window.titlebarAppearsTransparent)
        XCTAssertEqual(window.titleVisibility, .hidden)
    }

    func testTheButtonsStandOnTheLineOfTheHeader() throws {
        guard #available(macOS 11.0, *) else {
            throw XCTSkip("The buttons can only be placed on macOS 11 and later.")
        }
        let window = makeWindow()

        let buttons = try buttons(of: window)

        XCTAssertEqual(buttons[0].midX, 26, accuracy: 0.5)
        for button in buttons { XCTAssertEqual(button.midY, 26, accuracy: 0.5) }
        // The header of the page begins 88 points from the left.
        XCTAssertLessThanOrEqual(buttons[2].maxX, 80)
    }

    func testTheButtonsStayWhenTheWindowChanges() throws {
        let window = makeWindow()
        let before = try buttons(of: window)

        window.setFrame(NSRect(x: 0, y: 0, width: 980, height: 600), display: false)
        XCTAssertEqual(try buttons(of: window), before)

        window.appearance = NSAppearance(named: .darkAqua)
        XCTAssertEqual(try buttons(of: window), before)

        window.setFrame(frame, display: false)
        window.appearance = NSAppearance(named: .aqua)
        XCTAssertEqual(try buttons(of: window), before)
    }

    func testOnlyTheButtonsKeepClicksFromThePage() throws {
        let window = makeWindow()
        let page = try XCTUnwrap(window.contentView)
        WindowDragShield.cover(page)
        let whole = try XCTUnwrap(page.superview)
        let buttons = try buttons(of: window)
        func getsClick(_ x: CGFloat, _ down: CGFloat) -> Bool {
            whole.hitTest(NSPoint(x: x, y: frame.height - down)) === page
        }

        for x in stride(from: CGFloat(8), to: frame.width - 8, by: 4) {
            for down in stride(from: CGFloat(2), to: 80, by: 4) {
                let isButton = buttons.contains { button in
                    button.insetBy(dx: -2, dy: -2).contains(NSPoint(x: x, y: down))
                }
                XCTAssertTrue(isButton || getsClick(x, down), "\(x) from the left, \(down) down")
            }
        }
        for button in buttons { XCTAssertFalse(getsClick(button.midX, button.midY)) }
    }

    func testTheShieldCoversThePageAlsoAfterResizing() throws {
        let page = NSView(frame: frame)
        WindowDragShield.cover(page)
        let shield = try XCTUnwrap(page.subviews.first)

        page.setFrameSize(NSSize(width: 980, height: 600))

        XCTAssertEqual(shield.frame, page.bounds)
        XCTAssertTrue(shield.acceptsFirstResponder)
        XCTAssertFalse(shield.mouseDownCanMoveWindow)
        XCTAssertFalse(shield.canBecomeKeyView)
    }

    /// AppKit keeps the area by which the mouse moves a window for itself. Where
    /// it can be read, it has to be empty.
    func testNothingMovesTheWindowByItself() throws {
        let window = makeWindow()
        let page = try XCTUnwrap(window.contentView)
        let reset = NSSelectorFromString("_resetDragMargins")
        let describe = NSSelectorFromString("_lastDragRegionDataDescription")
        guard window.responds(to: reset), window.responds(to: describe) else {
            throw XCTSkip("This macOS does not tell the area.")
        }
        func area() -> String {
            window.perform(reset)
            return String(describing: window.perform(describe)?.takeUnretainedValue())
        }
        let open = area()

        WindowDragShield.cover(page)

        XCTAssertNotEqual(area(), open)
        XCTAssertTrue(area().localizedCaseInsensitiveContains("empty"), area())
    }

    func testTheTitleBarHidesInFullScreen() {
        let controller = AppWindowLifecycleController()

        let options = controller.window(
            makeWindow(),
            willUseFullScreenPresentationOptions: [.fullScreen, .autoHideMenuBar, .autoHideDock]
        )

        XCTAssertEqual(options, [.fullScreen, .autoHideMenuBar, .autoHideDock, .autoHideToolbar])
    }
}
