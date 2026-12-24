import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// The buttons of the guide: what the pointer and the keyboard do, and what is
/// to be seen of it. The window never comes to the screen.
final class PillButtonTests: XCTestCase {
    private var window = SpyWindow()
    private var button = PillButton("Check Again", kind: .soft, scale: 1)
    private var presses = 0

    override func setUp() {
        super.setUp()
        window = SpyWindow()
        window.appearance = NSAppearance(named: .aqua)
        presses = 0
        button = PillButton("Check Again", kind: .soft, scale: 1)
        button.onPress = { [weak self] in self?.presses += 1 }
        button.setFrameOrigin(NSPoint(x: 40, y: 40))
        window.contentView?.addSubview(button)
    }

    private func mouse(_ type: NSEvent.EventType, inside: Bool = true) throws -> NSEvent {
        let middle = NSPoint(x: button.bounds.midX, y: button.bounds.midY)
        let place = button.convert(inside ? middle : NSPoint(x: -20, y: -20), to: nil)
        if [.mouseEntered, .mouseExited].contains(type) {
            return try XCTUnwrap(NSEvent.enterExitEvent(
                with: type,
                location: place,
                modifierFlags: [],
                timestamp: 0,
                windowNumber: window.windowNumber,
                context: nil,
                eventNumber: 0,
                trackingNumber: 0,
                userData: nil
            ))
        }
        return try XCTUnwrap(NSEvent.mouseEvent(
            with: type,
            location: place,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ))
    }

    /// Lets the movements come to rest. On a busy computer they take longer.
    private func rest() {
        let latest = Date(timeIntervalSinceNow: 5)
        while button.isMoving, Date() < latest {
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        XCTAssertFalse(button.isMoving)
    }

    /// A place on the pill beside the letters.
    private var ground: NSPoint { NSPoint(x: button.pill.minX + 10, y: button.pill.midY) }
    /// A place in the middle of the ring.
    private var ring: NSPoint { NSPoint(x: button.pill.midX, y: 1.5) }

    // MARK: - Pointer

    func testAClickPressesOnce() throws {
        button.mouseDown(with: try mouse(.leftMouseDown))
        XCTAssertEqual(presses, 0)
        button.mouseUp(with: try mouse(.leftMouseUp))

        XCTAssertEqual(presses, 1)
    }

    func testLettingGoBesideTheButtonDoesNothing() throws {
        button.mouseDown(with: try mouse(.leftMouseDown))
        button.mouseDragged(with: try mouse(.leftMouseDragged, inside: false))
        button.mouseUp(with: try mouse(.leftMouseUp, inside: false))

        XCTAssertEqual(presses, 0)
    }

    func testComingBackWithThePointerCounts() throws {
        button.mouseDown(with: try mouse(.leftMouseDown))
        button.mouseDragged(with: try mouse(.leftMouseDragged, inside: false))
        button.mouseDragged(with: try mouse(.leftMouseDragged))
        button.mouseUp(with: try mouse(.leftMouseUp))

        XCTAssertEqual(presses, 1)
    }

    func testTheRoomForTheRingIsNotAPartOfTheButton() {
        let inside = NSPoint(x: button.frame.midX, y: button.frame.midY)
        let beside = NSPoint(x: button.frame.midX, y: button.frame.minY + 2)

        XCTAssertTrue(button.hitTest(inside) === button)
        XCTAssertNil(button.hitTest(beside))
    }

    func testOneClickIsEnoughFromAnotherApp() {
        XCTAssertTrue(button.acceptsFirstMouse(for: nil))
    }

    func testChangesItsColorBelowThePointer() throws {
        let palette = WindowPalette.light
        XCTAssertTrue(try button.picture().shows(palette.soft.ground, at: ground))

        button.mouseEntered(with: try mouse(.mouseEntered))
        rest()
        XCTAssertTrue(try button.picture().shows(palette.softOver.ground, at: ground))

        button.mouseExited(with: try mouse(.mouseExited))
        rest()
        XCTAssertTrue(try button.picture().shows(palette.soft.ground, at: ground))
    }

    func testShrinksALittleWhileItIsPressed() throws {
        let edge = NSPoint(x: button.pill.minX + 1, y: button.pill.midY)
        XCTAssertFalse(try button.picture().isEmpty(at: edge))

        button.mouseDown(with: try mouse(.leftMouseDown))
        rest()
        XCTAssertTrue(try button.picture().isEmpty(at: edge))

        button.mouseUp(with: try mouse(.leftMouseUp))
        rest()
        XCTAssertFalse(try button.picture().isEmpty(at: edge))
    }

    func testFollowsTheTheme() throws {
        window.appearance = NSAppearance(named: .darkAqua)

        XCTAssertTrue(
            try button.picture().shows(WindowPalette.dark.soft.ground, at: ground)
        )
    }

    // MARK: - Keyboard

    private func press(_ character: String, code: UInt16) throws -> NSEvent {
        let event = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: character,
            charactersIgnoringModifiers: character,
            isARepeat: false,
            keyCode: code
        ))
        return try XCTUnwrap(makeCurrent(event))
    }

    /// Makes an event the one that AppKit is working on.
    @discardableResult
    private func makeCurrent(_ event: NSEvent) -> NSEvent? {
        NSApp.postEvent(event, atStart: true)
        return NSApp.nextEvent(
            matching: NSEvent.EventTypeMask(type: event.type),
            until: .distantPast,
            inMode: .default,
            dequeue: true
        )
    }

    func testReturnAndSpacePressTheButtonThatHasTheFocus() throws {
        window.makeFirstResponder(button)

        for (character, code) in [("\r", 36), ("\u{3}", 76), (" ", 49)] as [(String, UInt16)] {
            presses = 0
            window.sendEvent(try press(character, code: code))
            XCTAssertEqual(presses, 1, "key \(code)")
        }
    }

    func testTheRingShowsTheFocusOfTheKeyboardOnly() throws {
        _ = try press("\t", code: 48)
        XCTAssertTrue(window.makeFirstResponder(button))
        XCTAssertTrue(try button.picture().shows(WindowPalette.light.ink, at: ring))

        XCTAssertTrue(window.makeFirstResponder(nil))
        XCTAssertTrue(try button.picture().isEmpty(at: ring))

        makeCurrent(try mouse(.leftMouseDown))
        XCTAssertTrue(window.makeFirstResponder(button))
        XCTAssertTrue(try button.picture().isEmpty(at: ring))
    }

    func testAButtonIsReachedWithTabWhateverMacOSIsSetTo() {
        XCTAssertTrue(button.acceptsFirstResponder)
        XCTAssertTrue(button.canBecomeKeyView)
    }

    // MARK: - Size and name

    func testIsAsWideAsItsWords() {
        let bigger = PillButton("Check Again", kind: .solid, scale: 20 / 14)
        let longer = PillButton("Open System Settings", kind: .solid, scale: 1)

        XCTAssertEqual(button.pill.width, 116.6, accuracy: 0.2)
        XCTAssertEqual(button.pill.height, 42)
        XCTAssertEqual(bigger.pill.width, 151.1, accuracy: 0.2)
        XCTAssertEqual(bigger.pill.height, 42)
        XCTAssertEqual(longer.pill.width, 180.7, accuracy: 0.2)
    }

    func testVoiceOverSaysTheWords() throws {
        let element = try XCTUnwrap(
            NSAccessibility.unignoredDescendant(of: button) as? NSAccessibilityProtocol
        )

        XCTAssertEqual(element.accessibilityRole(), .button)
        XCTAssertEqual(element.accessibilityTitle(), "Check Again")
    }

    // MARK: - Movement

    func testAMovementComesToRest() {
        var glide = Glide()
        glide.isOn = true

        XCTAssertTrue(glide.advance(Glide.duration / 2))
        XCTAssertGreaterThan(glide.now, 0)
        XCTAssertLessThan(glide.now, 1)
        XCTAssertFalse(glide.advance(Glide.duration / 2))
        XCTAssertEqual(glide.now, 1)
        XCTAssertFalse(glide.advance(1))
        XCTAssertEqual(glide.now, 1)
    }

    func testAMovementTurnsBackFromWhereItIs() {
        var glide = Glide()
        glide.isOn = true
        _ = glide.advance(Glide.duration / 3)
        let reached = glide.now

        glide.isOn = false

        XCTAssertTrue(glide.advance(0))
        XCTAssertEqual(glide.now, reached)
        XCTAssertFalse(glide.advance(Glide.duration))
        XCTAssertEqual(glide.now, 0)
    }
}
