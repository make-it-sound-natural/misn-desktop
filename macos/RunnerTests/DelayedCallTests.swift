import XCTest
@testable import Make_It_Sound_Natural

final class DelayedCallTests: XCTestCase {
    private var waiting: [() -> Void] = []
    private var done: [String] = []
    private lazy var call = DelayedCall { [weak self] _, action in
        self?.waiting.append(action)
    }

    private func start(_ name: String) {
        call.start(after: 1) { [weak self] in self?.done.append(name) }
    }

    func testTheLastCallWins() {
        start("first")
        start("second")

        waiting.forEach { $0() }

        XCTAssertEqual(done, ["second"])
    }

    func testACancelledCallNeverComes() {
        start("only")
        call.cancel()

        waiting.forEach { $0() }

        XCTAssertTrue(done.isEmpty)
    }

    func testWaitsByItself() {
        let isDone = expectation(description: "the time is over")
        let call = DelayedCall()

        call.start(after: 0.01) { isDone.fulfill() }

        wait(for: [isDone], timeout: 1)
    }
}
