import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// The movement and the place of the bubble.
final class BubbleViewTests: XCTestCase {
    private let area = NSRect(x: 0, y: 0, width: 1000, height: 800)

    private func disc(_ left: CGFloat, _ low: CGFloat) -> NSRect {
        StatusBubble.discFrame(near: NSPoint(x: left, y: low), offset: 15, in: area)
    }

    // MARK: - Unfolding

    func testThePillWaitsForTheCheckMark() {
        var motion = PillMotion()
        motion.open(to: 300)

        XCTAssertTrue(motion.advance(PillMotion.pause - 0.01))
        XCTAssertEqual(motion.width, 0)
        XCTAssertEqual(motion.words, 0)

        XCTAssertFalse(motion.advance(PillMotion.unfolding + 0.05))
        XCTAssertEqual(motion.width, 300)
        XCTAssertEqual(motion.words, 1)
    }

    func testThePillOnlyGrowsWhileItOpens() {
        var motion = PillMotion()
        motion.open(to: 300)
        var widths: [CGFloat] = []

        while motion.advance(1 / 60) { widths.append(motion.width) }

        XCTAssertEqual(widths, widths.sorted())
    }

    func testAnOpenPillChangesAtOnce() {
        var motion = PillMotion()
        motion.open(to: 300)
        _ = motion.advance(.infinity)

        motion.open(to: 200)
        _ = motion.advance(0.1)

        XCTAssertLessThan(motion.width, 300)
        XCTAssertGreaterThan(motion.width, 200)
    }

    func testTheDiscDoesNotMoveWhileThePillOpens() {
        for toLeft in [false, true] {
            let view = BubbleView()
            let closed = view.pill.frame

            view.unfold(
                NSView(frame: NSRect(x: 0, y: 0, width: 300, height: BubbleView.disc)),
                toLeft: toLeft,
                animated: false
            )

            let open = view.pill.frame
            XCTAssertEqual(open.width, BubbleView.disc + 300)
            if toLeft {
                XCTAssertEqual(open.maxX, closed.maxX)
            } else {
                XCTAssertEqual(open.minX, closed.minX)
            }
        }
    }

    // MARK: - Place

    func testStandsBelowThePointerOnTheRight() {
        XCTAssertEqual(disc(500, 400).origin, NSPoint(x: 515, y: 331))
    }

    func testChangesTheSideAtTheEdgesAndNeverLiesUnderThePointer() {
        for left in stride(from: CGFloat(0), through: 1000, by: 50) {
            for low in stride(from: CGFloat(0), through: 800, by: 50) {
                let frame = disc(left, low)
                XCTAssertTrue(area.contains(frame), "\(left), \(low)")
                XCTAssertFalse(frame.contains(NSPoint(x: left, y: low)), "\(left), \(low)")
            }
        }
    }

    // MARK: - The mark

    func testTheMarkComesToRestInEveryResult() {
        for pose in MarkPose.allCases where pose != .running {
            var motion = MarkMotion(at: .running)
            _ = (0..<30).map { _ in motion.advance(to: .running, seconds: 1 / 60) }
            var frames = 0

            while motion.advance(to: pose, seconds: 1 / 60), frames < 600 { frames += 1 }

            XCTAssertLessThan(frames, 120, "\(pose)")
            XCTAssertEqual(motion.tint, 1)
        }
    }

    func testTheRunningMarkKeepsMoving() {
        var motion = MarkMotion(at: .running)
        for _ in 0..<600 {
            XCTAssertTrue(motion.advance(to: .running, seconds: 1 / 60))
        }
    }
}
