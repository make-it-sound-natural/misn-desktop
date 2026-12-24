import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

final class ReduceMotionObserverTests: XCTestCase {
    private let center = NotificationCenter()
    private var isReduced = true
    private var heard: [Bool] = []

    private func makeObserver() -> ReduceMotionObserver {
        ReduceMotionObserver(
            center: center,
            isReduced: { [unowned self] in self.isReduced },
            onChange: { [unowned self] in self.heard.append($0) }
        )
    }

    private func change(to value: Bool) {
        isReduced = value
        center.post(
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil
        )
        drainMainQueue()
    }

    func testTellsEveryChange() {
        let observer = makeObserver()

        change(to: true)
        change(to: false)

        XCTAssertEqual(heard, [true, false])
        withExtendedLifetime(observer) {}
    }

    func testIsSilentAfterItsEnd() {
        _ = makeObserver()

        change(to: true)

        XCTAssertTrue(heard.isEmpty)
    }
}
