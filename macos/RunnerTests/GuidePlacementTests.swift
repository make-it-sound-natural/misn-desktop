import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// Where the guide stands beside the window of System Settings.
final class GuidePlacementTests: XCTestCase {
    private let size = NSSize(width: 320, height: 300)
    private let screen = NSRect(x: 0, y: 0, width: 1440, height: 870)

    private func origin(beside settings: NSRect?, on visible: NSRect? = nil) -> NSPoint {
        GuidePlacement.origin(of: size, beside: settings, in: visible ?? screen)
    }

    func testStandsRightOfSystemSettingsWithTheTopsInLine() {
        let settings = NSRect(x: 200, y: 200, width: 700, height: 500)

        XCTAssertEqual(origin(beside: settings), NSPoint(x: 916, y: 400))
    }

    func testStandsLeftWithoutRoomOnTheRight() {
        let settings = NSRect(x: 700, y: 200, width: 700, height: 500)

        XCTAssertEqual(origin(beside: settings), NSPoint(x: 364, y: 400))
    }

    func testGoesToTheLeftEdgeWithoutRoomOnEitherSide() {
        let settings = NSRect(x: 200, y: 200, width: 1100, height: 500)

        XCTAssertEqual(origin(beside: settings), NSPoint(x: 8, y: 400))
    }

    func testGoesToTheTopRightWithoutAWindow() {
        XCTAssertEqual(origin(beside: nil), NSPoint(x: 1112, y: 562))
    }

    func testTakesTheScreenThatShowsMostOfSystemSettings() {
        let screens = [screen, NSRect(x: 1440, y: 0, width: 1920, height: 1080)]
        func chosen(_ x: CGFloat) -> Int? {
            GuidePlacement.screenShowing(
                most: NSRect(x: x, y: 100, width: 700, height: 500),
                of: screens
            )
        }

        XCTAssertEqual(chosen(100), 0)
        XCTAssertEqual(chosen(1500), 1)
        XCTAssertEqual(chosen(1000), 0)
        XCTAssertEqual(chosen(1200), 1)
        XCTAssertNil(GuidePlacement.screenShowing(most: screen, of: []))
    }

    func testStaysOnTheScreenOfSystemSettings() {
        let second = NSRect(x: 1440, y: -200, width: 1920, height: 1055)
        let settings = NSRect(x: 1500, y: 100, width: 700, height: 500)

        XCTAssertEqual(origin(beside: settings, on: second), NSPoint(x: 2216, y: 300))
    }

    func testKeepsAwayFromTheEdgesOfTheScreen() {
        let low = NSRect(x: 200, y: -300, width: 700, height: 500)
        let high = NSRect(x: 200, y: 600, width: 700, height: 500)

        XCTAssertEqual(origin(beside: low).y, 8)
        XCTAssertEqual(origin(beside: high).y, 562)
    }

    func testCountsTheHeightFromTheBottomOfTheFirstScreen() {
        let quartz = CGRect(x: 100, y: 50, width: 700, height: 500)

        XCTAssertEqual(
            GuidePlacement.flipped(quartz, primaryHeight: 900),
            NSRect(x: 100, y: 350, width: 700, height: 500)
        )
    }

    func testAHigherGuideGrowsDownward() {
        let guide = NSRect(x: 900, y: 400, width: 240, height: 216)

        XCTAssertEqual(
            GuidePlacement.frame(of: guide, height: 300, in: screen),
            NSRect(x: 900, y: 316, width: 240, height: 300)
        )
    }

    func testAGuideLowOnTheScreenGrowsUpward() {
        let guide = NSRect(x: 900, y: 20, width: 240, height: 216)

        XCTAssertEqual(GuidePlacement.frame(of: guide, height: 300, in: screen).minY, 8)
    }

    func testTheArrowTurnsToTheSideOfSystemSettings() {
        let guide = NSRect(x: 500, y: 100, width: 320, height: 500)
        let left = NSRect(x: 0, y: 100, width: 700, height: 500)
        let right = NSRect(x: 600, y: 100, width: 700, height: 500)

        XCTAssertEqual(GuidePlacement.arrow(from: guide, to: left), .left)
        XCTAssertEqual(GuidePlacement.arrow(from: guide, to: right), .right)
        XCTAssertNil(GuidePlacement.arrow(from: guide, to: nil))
    }
}
