import Foundation

/// Owns the persisted diagnostics switch and resolves the log directories.
final class DiagnosticsSettings {
    static let enabledKey = "diagnostics_enabled"

    /// Supplies the build mode when the caller does not inject one.
    static let isDebugBuildDefault: Bool = {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }()

    let isDebugBuild: Bool
    let rootDirectory: URL

    private let defaults: UserDefaults
    private let environment: [String: String]
    private let fileManager: FileManager

    init(
        defaults: UserDefaults = .standard,
        environment: [String: String] =
            ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default,
        isDebugBuild: Bool = DiagnosticsSettings.isDebugBuildDefault,
        rootDirectory: URL? = nil
    ) {
        self.defaults = defaults
        self.environment = environment
        self.fileManager = fileManager
        self.isDebugBuild = isDebugBuild

        if let rootDirectory {
            self.rootDirectory = rootDirectory
        } else if isDebugBuild,
                  let path = environment["MISN_DIAGNOSTICS_DIR"],
                  !path.trimmingCharacters(in: .whitespacesAndNewlines)
                    .isEmpty {
            self.rootDirectory = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            self.rootDirectory = fileManager.homeDirectoryForCurrentUser
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Logs", isDirectory: true)
                .appendingPathComponent(AppDefaults.appName, isDirectory: true)
        }
    }

    /// Reads the current persisted switch value from any thread.
    var isEnabled: Bool {
        defaults.bool(forKey: Self.enabledKey)
    }

    /// Persists the switch after ensuring the directory exists when enabling.
    func setEnabled(_ enabled: Bool) throws {
        if enabled {
            try createRootDirectory()
        }
        defaults.set(enabled, forKey: Self.enabledKey)
    }

    /// Includes environment overrides in debug builds.
    var recordsRequests: Bool {
        isEnabled || (isDebugBuild && (
            environment["MISN_SAVE_ACCESSIBILITY_CONTEXT"] == "1" ||
            environment["MISN_SAVE_SCREENSHOT_CONTEXT"] == "1"
        ))
    }

    var requestsDirectory: URL {
        rootDirectory.appendingPathComponent("requests", isDirectory: true)
    }

    /// Whether a log or a request record is on disk. Finder may have left a
    /// hidden file of its own in the folder; that does not count.
    var hasFiles: Bool {
        let logs = [LogFileSink.fileName, LogFileSink.previousFileName]
        let hasLog = logs.contains {
            fileManager.fileExists(
                atPath: rootDirectory.appendingPathComponent($0).path
            )
        }
        let records = try? fileManager.contentsOfDirectory(
            at: requestsDirectory,
            includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles
        )
        return hasLog || records?.isEmpty == false
    }

    /// Creates the logs folder and any missing parent directories.
    func createRootDirectory() throws {
        try fileManager.createDirectory(
            at: rootDirectory,
            withIntermediateDirectories: true
        )
    }
}
