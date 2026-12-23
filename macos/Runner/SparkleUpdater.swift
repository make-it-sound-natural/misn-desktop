import Foundation
import Sparkle

/// How a check for updates has ended that the user has asked for.
enum UpdateCheckOutcome: Equatable {
    /// There is no newer version for this Mac.
    case upToDate

    /// There is one. Sparkle shows it in a window of its own.
    case found

    /// The user has closed the window of Sparkle before there was an answer.
    /// Or nobody was asked, because Sparkle still shows what it has found.
    case stopped

    /// Sparkle could not find out, for this reason. It is empty when the server
    /// has not answered: the settings have words of their own for that.
    case failed(String)

    /// What Flutter gets.
    var message: [String: Any] {
        switch self {
        case .upToDate:
            return ["outcome": "upToDate", "success": true, "error": NSNull()]
        case .found:
            return ["outcome": "found", "success": true, "error": NSNull()]
        case .stopped:
            return ["outcome": "stopped", "success": false, "error": NSNull()]
        case .failed(let reason):
            return ["outcome": "failed", "success": false, "error": reason]
        }
    }
}

/// Manages Sparkle auto-updates for the application.
/// Sparkle checks for updates from the appcast.xml hosted on GitHub.
///
/// This implementation suppresses errors for automatic background checks
/// while still showing errors when the user explicitly requests an update check.
final class SparkleUpdater: NSObject, SPUUpdaterDelegate {

    static let shared = SparkleUpdater()

    private let appLog = AppLog(category: "SparkleUpdater")
    private var updaterController: SPUStandardUpdaterController?

    /// Lets Sparkle look for updates and show what it finds. While it shows an
    /// update, this only brings its window to the front. Without an updater, as
    /// in debug builds, it is nil.
    private var startCheck: (() -> Void)?

    /// Whether the user can ask Sparkle for something now. That is so while it
    /// shows an update, but not while it loads one unseen.
    private var canCheckForUpdates: () -> Bool

    /// Waits for the outcome of the check that the user has asked for.
    private var onOutcome: ((UpdateCheckOutcome) -> Void)?

    /// Whether Sparkle has found an update and is not done with it yet.
    private var hasUpdate = false

    init(
        startCheck: (() -> Void)? = nil,
        canCheckForUpdates: @escaping () -> Bool = { false }
    ) {
        self.startCheck = startCheck
        self.canCheckForUpdates = canCheckForUpdates
        super.init()
    }

    /// Initialize Sparkle updater. Call this in applicationDidFinishLaunching.
    /// Note: Only initializes in Release builds to avoid update check errors during development.
    func initialize() {
        #if !DEBUG
        // Create the updater controller without auto-starting
        // This allows us to handle startup errors gracefully
        let controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: self,
            userDriverDelegate: nil
        )
        updaterController = controller
        startCheck = { controller.checkForUpdates(nil) }
        canCheckForUpdates = { controller.updater.canCheckForUpdates }

        // Manually start the updater, silently ignoring any errors
        // This prevents scary dialogs on first launch when appcast is empty
        do {
            try controller.updater.start()
        } catch {
            // Silently ignore startup errors (e.g., empty appcast, no EdDSA key)
            appLog.log(
                "Startup error (suppressed): \(error.localizedDescription)"
            )
        }
        #endif
    }

    /// Checks for updates because the user wants to know (e.g., in Settings).
    /// - Parameter completion: Is called once, as soon as it is known whether
    ///   there is an update. Sparkle may show more after that.
    func checkForUpdates(
        completion: @escaping (UpdateCheckOutcome) -> Void
    ) {
        finishCheck(.stopped)
        onOutcome = completion
        guard let startCheck = startCheck else { return finishCheck(.stopped) }
        // Sparkle only brings the window with an update to the front then, and
        // calls none of the methods below.
        let isUpdateShown = hasUpdate && canCheckForUpdates()
        startCheck()
        if isUpdateShown { finishCheck(.stopped) }
    }

    private func finishCheck(_ outcome: UpdateCheckOutcome) {
        let completion = onOutcome
        onOutcome = nil
        completion?(outcome)
    }

    /// Get the last update check date.
    var lastUpdateCheckDate: Date? {
        updaterController?.updater.lastUpdateCheckDate
    }

    /// Get whether automatic update checks are enabled.
    var automaticallyChecksForUpdates: Bool {
        get {
            #if DEBUG
            return false
            #else
            return updaterController?.updater.automaticallyChecksForUpdates ?? false
            #endif
        }
        set {
            #if !DEBUG
            updaterController?.updater.automaticallyChecksForUpdates = newValue
            #endif
        }
    }

    // MARK: - SPUUpdaterDelegate

    func updater(
        _ updater: SPUUpdater,
        didFindValidUpdate item: SUAppcastItem
    ) {
        appLog.log("Update check has found a newer version")
        hasUpdate = true
        finishCheck(.found)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: Error) {
        appLog.log("Update check has found nothing newer")
        finishCheck(.upToDate)
    }

    /// Called when the updater encounters an error, and also when it has found
    /// nothing.
    /// We only show errors for user-initiated checks.
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let errorMessage = error.localizedDescription

        if onOutcome != nil {
            // User explicitly requested a check, so notify them of the error
            appLog.log("User-initiated check failed: \(errorMessage)")
            finishCheck(.failed(isServerSilent(error) ? "" : errorMessage))
        } else {
            // Automatic check failed - silently ignore
            appLog.log("Automatic check failed (suppressed): \(errorMessage)")
        }
    }

    /// Whether nobody has answered when Sparkle asked for the newest version.
    /// It wraps the error of the network several times. After it has found an
    /// update, the same error means that the update itself did not come.
    private func isServerSilent(_ error: Error) -> Bool {
        let causes = sequence(first: error as NSError) {
            $0.userInfo[NSUnderlyingErrorKey] as? NSError
        }
        return !hasUpdate && causes.contains { $0.domain == NSURLErrorDomain }
    }

    /// Called at the very end. When nothing is known by then, the user has
    /// stopped the check.
    func updater(
        _ updater: SPUUpdater,
        didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
        error: Error?
    ) {
        hasUpdate = false
        finishCheck(.stopped)
    }
}
