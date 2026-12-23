import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// What a press on an empty part of the page does with the window.
final class WindowDraggerTests: XCTestCase {
    private let window = SpyWindow()
    private let settings = DoubleClickSettings()
    private var isButtonDown = true
    private var ended: [NSEvent] = []
    private lazy var dragger = WindowDragger(
        window: window,
        isButtonDown: { [unowned self] in isButtonDown },
        defaults: settings,
        endPress: { [unowned self] in ended.append($0) }
    )

    private func press(_ clickCount: Int = 1) throws {
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown,
            location: NSPoint(x: 120, y: 280),
            modifierFlags: [],
            timestamp: 1,
            windowNumber: window.windowNumber,
            context: nil,
            eventNumber: 7,
            clickCount: clickCount,
            pressure: 1
        )
        dragger.remember(try XCTUnwrap(event))
    }

    func testMovesTheWindowAndEndsThePressForThePage() throws {
        try press()

        dragger.drag()

        XCTAssertEqual(window.asked, ["drag"])
        XCTAssertEqual(ended.map(\.type), [.leftMouseUp])
        XCTAssertEqual(ended.first?.locationInWindow, NSPoint(x: 120, y: 280))
    }

    func testDoesNotMoveTheWindowWhenTheButtonIsUpAlready() throws {
        try press()
        isButtonDown = false

        dragger.drag()

        XCTAssertEqual(window.asked, [])
        XCTAssertTrue(ended.isEmpty)
    }

    func testADoubleClickActsOnceOnItsSecondClick() throws {
        try press()
        dragger.click()
        XCTAssertEqual(window.asked, [])

        try press(2)
        dragger.click()
        XCTAssertEqual(window.asked, ["zoom"])

        try press(3)
        dragger.click()
        XCTAssertEqual(window.asked, ["zoom"])
    }

    func testADoubleClickDoesWhatTheSettingSays() throws {
        settings.action = "Minimize"
        try press()
        dragger.click()
        try press(2)
        dragger.click()
        XCTAssertEqual(window.asked, ["minimize"])

        settings.action = "None"
        try press()
        dragger.click()
        try press(2)
        dragger.click()
        XCTAssertEqual(window.asked, ["minimize"])
    }

    func testReadsTheSettingOfMacOS() {
        let expected: [String?: TitleBarDoubleClick] = [
            "Maximize": .zoom, "Fill": .zoom, "Minimize": .minimize, "None": .nothing, nil: .zoom
        ]
        for (action, result) in expected {
            settings.action = action
            XCTAssertEqual(TitleBarDoubleClick(in: settings), result, action ?? "not set")
        }
    }

    func testTheOldSwitchForMinimizingCountsOnlyWithoutTheNewSetting() {
        settings.minimizes = true
        XCTAssertEqual(TitleBarDoubleClick(in: settings), .zoom)

        settings.action = nil
        XCTAssertEqual(TitleBarDoubleClick(in: settings), .minimize)
    }

    /// The first click opened something and its button is gone. The second one
    /// lands on the empty header.
    func testOneClickOnAButtonAndOneBesideItAreNoDoubleClick() throws {
        try press()
        try press(2)

        dragger.click()

        XCTAssertEqual(window.asked, [])
    }

    func testAPageThatAnswersLateLosesNoDoubleClick() throws {
        try press()
        try press(2)

        dragger.click()
        dragger.click()

        XCTAssertEqual(window.asked, ["zoom"])
    }

    func testTwoClicksFarApartAreNoDoubleClick() throws {
        for _ in 1...3 {
            try press()
            dragger.click()
        }

        XCTAssertEqual(window.asked, [])
    }

    func testAWindowThatFillsTheScreenKeepsItsSize() throws {
        window.fillsScreen = true

        try press()
        dragger.click()
        try press(2)
        dragger.click()

        XCTAssertEqual(window.asked, [])
    }
}
