import Sparkle
import XCTest
@testable import Make_It_Sound_Natural

/// What the settings hear of a check for updates.
final class SparkleUpdaterTests: XCTestCase {
    private var updater: SparkleUpdater!
    private var outcomes: [UpdateCheckOutcome] = []

    /// Is never started, so it looks for nothing and shows nothing.
    private let sparkle = SPUStandardUpdaterController(
        startingUpdater: false,
        updaterDelegate: nil,
        userDriverDelegate: nil
    ).updater

    private let nothingFound = NSError(
        domain: SUSparkleErrorDomain,
        code: Int(SUError.noUpdateError.rawValue)
    )

    override func setUp() {
        super.setUp()
        outcomes = []
        updater = SparkleUpdater(startCheck: {})
    }

    private func check() {
        updater.checkForUpdates { [weak self] in self?.outcomes.append($0) }
    }

    func testSaysThatTheAppIsUpToDate() {
        check()
        XCTAssertEqual(outcomes, [], "Sparkle has not answered yet")

        updater.updaterDidNotFindUpdate(sparkle, error: nothingFound)
        // Sparkle calls these as well when it has found nothing.
        updater.updater(sparkle, didAbortWithError: nothingFound)
        updater.updater(
            sparkle,
            didFinishUpdateCycleFor: .updates,
            error: nothingFound
        )

        XCTAssertEqual(outcomes, [.upToDate])
    }

    func testDoesNotSayUpToDateWhenThereIsANewerVersion() {
        check()

        updater.updater(sparkle, didFindValidUpdate: .empty())
        updater.updater(sparkle, didFinishUpdateCycleFor: .updates, error: nil)

        XCTAssertEqual(outcomes, [.found])
    }

    func testSaysWhyACheckHasFailed() {
        let error = NSError(
            domain: SUSparkleErrorDomain,
            code: 1,
            userInfo: [NSLocalizedDescriptionKey: "The feed is broken."]
        )
        check()

        updater.updater(sparkle, didAbortWithError: error)
        updater.updater(
            sparkle,
            didFinishUpdateCycleFor: .updates,
            error: error
        )

        XCTAssertEqual(outcomes, [.failed("The feed is broken.")])
    }

    // MARK: - An update that is known already

    func testBringsAnUpdateThatIsShownToTheFront() {
        var starts = 0
        updater = SparkleUpdater(
            startCheck: { starts += 1 },
            canCheckForUpdates: { true }
        )
        check()
        updater.updater(sparkle, didFindValidUpdate: .empty())

        check()
        XCTAssertEqual(starts, 2, "Sparkle shows its window then")
        XCTAssertEqual(outcomes, [.found, .found])

        updater.updater(sparkle, didFinishUpdateCycleFor: .updates, error: nil)
        check()
        XCTAssertEqual(outcomes, [.found, .found], "It is a new check")
    }

    /// Sparkle listens to the user during a check as well. That one answers.
    func testWaitsForACheckThatIsStillGoingOn() {
        updater = SparkleUpdater(startCheck: {}, canCheckForUpdates: { true })
        check()

        check()
        XCTAssertEqual(outcomes, [.stopped], "The second one has replaced it")

        updater.updaterDidNotFindUpdate(sparkle, error: nothingFound)
        XCTAssertEqual(outcomes, [.stopped, .upToDate])
    }

    func testWaitsWhileAnUpdateIsLoadedUnseen() {
        updater.updater(sparkle, didFindValidUpdate: .empty())

        check()

        XCTAssertEqual(outcomes, [], "There is no window that could be shown")
    }

    // MARK: - The end of a check

    func testEndsWhenTheUserClosesTheWindowOfSparkle() {
        check()

        updater.updater(sparkle, didFinishUpdateCycleFor: .updates, error: nil)

        XCTAssertEqual(outcomes, [.stopped])
    }

    func testEndsAtOnceWithoutAnUpdater() {
        updater = SparkleUpdater()

        check()

        XCTAssertEqual(outcomes, [.stopped])
    }

    func testAnswersEveryCheckOnce() {
        check()
        check()
        XCTAssertEqual(outcomes, [.stopped], "The second one has replaced it")

        updater.updaterDidNotFindUpdate(sparkle, error: nothingFound)

        XCTAssertEqual(outcomes, [.stopped, .upToDate])
    }

    func testTellsNothingOfAutomaticChecks() {
        updater.updaterDidNotFindUpdate(sparkle, error: nothingFound)
        updater.updater(sparkle, didAbortWithError: nothingFound)
        updater.updater(
            sparkle,
            didFinishUpdateCycleFor: .updatesInBackground,
            error: nothingFound
        )
        XCTAssertEqual(outcomes, [])

        check()
        XCTAssertEqual(outcomes, [])
    }
}
