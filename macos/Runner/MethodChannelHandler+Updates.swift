import Foundation
import FlutterMacOS

// MARK: - Update Method Handlers
extension MethodChannelHandler {
    func handleCheckForUpdates(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        appLog.log("checkForUpdates called")

        // Set up the callback to receive the result
        SparkleUpdater.shared.onUpdateCheckComplete = { success, error in
            DispatchQueue.main.async {
                if success {
                    result(["success": true, "error": NSNull()])
                } else {
                    result(["success": false, "error": error ?? "Unknown error"])
                }
            }
            // Clear the callback after use
            SparkleUpdater.shared.onUpdateCheckComplete = nil
        }

        // Trigger the update check
        SparkleUpdater.shared.checkForUpdates()
    }

    func handleGetAppVersion(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let build = info?["CFBundleVersion"] as? String ?? "Unknown"
        let bundleId = Bundle.main.bundleIdentifier ?? ""

        let releaseChannel: String
        if bundleId.hasSuffix(".nightly") {
            releaseChannel = "nightly"
        } else if bundleId.hasSuffix(".beta") {
            releaseChannel = "beta"
        } else {
            releaseChannel = "stable"
        }

        result([
            "version": version,
            "build": build,
            "releaseChannel": releaseChannel
        ])
    }

    func handleGetLastUpdateCheck(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        if let lastCheck = SparkleUpdater.shared.lastUpdateCheckDate {
            // Return ISO 8601 formatted date string
            let formatter = ISO8601DateFormatter()
            result(formatter.string(from: lastCheck))
        } else {
            result(nil)
        }
    }

    func handleGetAutomaticUpdateChecks(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        result(SparkleUpdater.shared.automaticallyChecksForUpdates)
    }

    func handleSetAutomaticUpdateChecks(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let enabled = call.arguments as? Bool else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Argument must be a boolean",
                details: nil
            ))
            return
        }
        appLog.log("setAutomaticUpdateChecks called with: \(enabled)")
        SparkleUpdater.shared.automaticallyChecksForUpdates = enabled
        result(nil)
    }
}
