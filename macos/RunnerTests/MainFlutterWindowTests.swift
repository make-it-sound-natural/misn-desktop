import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// What the window does with keys. No window comes to the screen here.
final class MainFlutterWindowTests: XCTestCase {
    private final class ShownWindow: MainFlutterWindow {
        override var isVisible: Bool { true }
    }

    /// Treats keys like the page of Flutter. It takes every key, and one that
    /// nobody in it wants goes on to the window.
    private final class Page: NSView {
        private(set) var presses = 0
        private var refused: NSEvent?

        override var acceptsFirstResponder: Bool { true }

        override func keyDown(with event: NSEvent) {
            presses += 1
            guard presses < 9 else { return }
            refused = event
            super.keyDown(with: event)
            refused = nil
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            if event === refused { return false }
            keyDown(with: event)
            return true
        }
    }

    private func makeWindow() -> (MainFlutterWindow, Page) {
        let window = ShownWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
        let page = Page(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        window.contentView = page
        window.makeFirstResponder(page)
        return (window, page)
    }

    private func press(
        _ keyCode: UInt16,
        _ characters: String,
        _ flags: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: flags,
            timestamp: 1,
            windowNumber: 0,
            context: nil,
            characters: characters,
            charactersIgnoringModifiers: characters,
            isARepeat: false,
            keyCode: keyCode
        ))
    }

    func testAnEscapeThatNobodyWantsDoesNotComeBack() throws {
        for event in [try press(53, "\u{1b}"), try press(47, ".", .command)] {
            let (window, page) = makeWindow()

            window.sendEvent(event)

            XCTAssertEqual(page.presses, 1, "key \(event.keyCode)")
        }
    }

    func testThePageGetsKeysWithCommand() throws {
        let (window, page) = makeWindow()

        XCTAssertTrue(window.performKeyEquivalent(with: try press(36, "\r", .command)))

        XCTAssertEqual(page.presses, 1)
    }
}
