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

    // MARK: - From one style to another

    func testOneNameGoesBeforeTheNextOneComes() {
        var motion = StyleMotion(at: .balanced)
        motion.go(to: .casual, naming: .casual)

        _ = motion.advance(0.06)
        XCTAssertLessThan(motion.names[.balanced] ?? 1, 0.1)
        XCTAssertEqual(motion.names[.casual], 0)

        _ = motion.advance(0.15)
        XCTAssertEqual(motion.names[.balanced], 0)
        XCTAssertEqual(motion.names[.casual], 1)
    }

    func testTheFrameSlidesToTheKeyAndStops() {
        var motion = StyleMotion(at: .balanced)
        motion.go(to: .concise, naming: .concise)
        var places: [Double] = []

        while motion.advance(1 / 60), places.count < 100 { places.append(motion.frame) }

        XCTAssertLessThan(places.count, 20)
        XCTAssertEqual(places, places.sorted())
        XCTAssertEqual(motion.frame, 3)
    }

    func testAPointerOnAKeyChangesOnlyTheName() {
        var motion = StyleMotion(at: .balanced)

        motion.go(to: .balanced, naming: .formal)
        _ = motion.advance(.infinity)

        XCTAssertEqual(motion.frame, 0)
        XCTAssertEqual(motion.names[.formal], 1)
    }

    func testTheFrameLetsClicksThroughToTheKeys() {
        let view = StyleKeysView(
            current: .casual, names: BubbleTexts().styles, palette: .light
        )
        let container = NSView(frame: view.frame)
        container.addSubview(view)
        let keys = view.subviews.compactMap { $0 as? StyleKeyButton }

        XCTAssertEqual(keys.count, 4)
        for key in keys {
            let middle = NSPoint(x: key.frame.midX, y: key.frame.midY)
            XCTAssertIdentical(view.hitTest(container.convert(middle, from: view)), key)
        }
    }

    // MARK: - Styles without a text

    private func keys(of view: StyleKeysView) -> [StyleKeyButton] {
        view.subviews.compactMap { $0 as? StyleKeyButton }
    }

    /// The styles that have a text move together and keep their digits.
    func testOnlyTheStylesWithATextHaveAKey() throws {
        for tones in [
            [.casual], [.balanced, .concise], [.balanced, .formal, .concise], StyleTone.allCases
        ] as [[StyleTone]] {
            let names = BubbleTexts().styles.filter { tones.contains($0.key) }
            for isMirrored in [false, true] {
                let view = StyleKeysView(
                    current: tones[0], names: names, palette: .light, isMirrored: isMirrored
                )
                let keys = keys(of: view)

                XCTAssertEqual(keys.map(\.tone), tones)
                XCTAssertEqual(keys.map(\.title), tones.map { String($0.digit) })
                for (key, next) in zip(keys, keys.dropFirst()) {
                    XCTAssertEqual(next.frame.minX - key.frame.maxX, 8, accuracy: 0.01)
                }
                let end = try XCTUnwrap(keys.last).frame.maxX
                XCTAssertLessThanOrEqual(end, view.bounds.maxX - (isMirrored ? 0 : 16))
            }
        }
    }

    func testTheFrameSlidesPastAStyleWithoutAText() {
        var motion = StyleMotion(at: .balanced, among: [.balanced, .formal, .concise])

        motion.go(to: .formal, naming: .formal)
        _ = motion.advance(.infinity)

        XCTAssertEqual(motion.frame, 1)
        XCTAssertEqual(motion.names[.formal], 1)
    }

    // MARK: - The clock

    func testWithoutAMovementTheClockGoesToTheEndAtOnce() {
        let clock = FrameClock()
        var steps: [Double] = []
        clock.step = { steps.append($0); return $0 < .infinity }

        clock.run(animated: true)
        XCTAssertTrue(clock.isRunning)
        XCTAssertTrue(steps.isEmpty)

        clock.run(animated: false)
        XCTAssertFalse(clock.isRunning)
        XCTAssertEqual(steps, [.infinity])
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

    /// Like those of a string. If they swung, they would hit the ring.
    func testTheEndsOfTheWaveStayPutWhenARunIsStopped() {
        // It may stop at any place of the wave.
        for before in stride(from: 10, to: 130, by: 10) {
            var motion = MarkMotion(at: .running)
            for _ in 0..<before { _ = motion.advance(to: .running, seconds: 1 / 60) }

            while motion.advance(to: .cancelled, seconds: 1 / 60) {
                for end in motion.line.ends {
                    XCTAssertEqual(end.y, 0, accuracy: 0.5, "after \(before) frames")
                }
            }
        }
    }

    func testTheRunningMarkKeepsMoving() {
        var motion = MarkMotion(at: .running)
        for _ in 0..<600 {
            XCTAssertTrue(motion.advance(to: .running, seconds: 1 / 60))
        }
    }
}

private extension CGPath {
    /// The first and the last point of a line.
    var ends: [CGPoint] {
        var points: [CGPoint] = []
        applyWithBlock { points.append($0.pointee.points[0]) }
        return [points.first, points.last].compactMap { $0 }
    }
}
