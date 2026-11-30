import XCTest
@testable import Make_It_Sound_Natural

/// Exercises persisted diagnostics settings and build-specific overrides.
final class DiagnosticsSettingsTests: XCTestCase {
    private let suiteName = "DiagnosticsSettingsTests.\(UUID().uuidString)"
    private let fileManager = FileManager.default
    private let temporaryDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)

    private var rootDirectory: URL {
        temporaryDirectory.appendingPathComponent(
            "diagnostics", isDirectory: true
        )
    }

    private var defaultRootPath: String {
        let homePath = fileManager.homeDirectoryForCurrentUser.path
        return "\(homePath)/Library/Logs/\(AppDefaults.appName)"
    }

    override func tearDown() {
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? fileManager.removeItem(at: temporaryDirectory)
        super.tearDown()
    }

    func testOffByDefault() throws {
        let settings = try makeSettings()

        XCTAssertFalse(settings.isEnabled)
        XCTAssertFalse(settings.recordsRequests)
    }

    func testEnabledFlagSurvivesANewInstance() throws {
        let settings = try makeSettings()
        try settings.setEnabled(true)

        let restoredSettings = try makeSettings()
        XCTAssertTrue(restoredSettings.isEnabled)
    }

    func testEnablingCreatesTheFolder() throws {
        let settings = try makeSettings()

        try settings.setEnabled(true)

        var isDirectory: ObjCBool = false
        XCTAssertTrue(fileManager.fileExists(
            atPath: rootDirectory.path, isDirectory: &isDirectory
        ))
        XCTAssertTrue(isDirectory.boolValue)
    }

    func testEnablingFailsAndStaysOffWhenTheFolderCannotBeCreated() throws {
        try fileManager.createDirectory(
            at: temporaryDirectory, withIntermediateDirectories: true
        )
        let file = temporaryDirectory.appendingPathComponent("file")
        try Data("existing file".utf8).write(to: file)
        let settings = DiagnosticsSettings(
            defaults: try makeDefaults(),
            environment: [:],
            isDebugBuild: false,
            rootDirectory: file.appendingPathComponent("diagnostics")
        )

        XCTAssertThrowsError(try settings.setEnabled(true))
        XCTAssertFalse(settings.isEnabled)
    }

    func testTurningOffKeepsTheFolder() throws {
        let settings = try makeSettings()
        try settings.setEnabled(true)
        let file = rootDirectory.appendingPathComponent("record")
        let data = Data("record".utf8)
        try data.write(to: file)

        try settings.setEnabled(false)

        XCTAssertFalse(settings.isEnabled)
        XCTAssertTrue(fileManager.fileExists(atPath: rootDirectory.path))
        XCTAssertEqual(try Data(contentsOf: file), data)
    }

    func testReleaseBuildIgnoresDebugVariables() throws {
        let settings = DiagnosticsSettings(
            defaults: try makeDefaults(),
            environment: [
                "MISN_SAVE_ACCESSIBILITY_CONTEXT": "1",
                "MISN_SAVE_SCREENSHOT_CONTEXT": "1",
                "MISN_DIAGNOSTICS_DIR": rootDirectory.path,
            ],
            isDebugBuild: false
        )

        XCTAssertFalse(settings.recordsRequests)
        XCTAssertEqual(settings.rootDirectory.path, defaultRootPath)
    }

    func testSwitchAloneRecordsRequestsInAReleaseBuild() throws {
        let settings = try makeSettings()

        try settings.setEnabled(true)

        XCTAssertTrue(settings.recordsRequests)
    }

    func testDebugBuildRecordsRequestsForEitherSaveVariable() throws {
        let defaults = try makeDefaults()
        for key in [
            "MISN_SAVE_ACCESSIBILITY_CONTEXT",
            "MISN_SAVE_SCREENSHOT_CONTEXT",
        ] {
            let enabled = DiagnosticsSettings(
                defaults: defaults,
                environment: [key: "1"],
                isDebugBuild: true,
                rootDirectory: rootDirectory
            )
            XCTAssertFalse(enabled.isEnabled, key)
            XCTAssertTrue(enabled.recordsRequests, key)

            for value in ["", "0", "true", " 1 "] {
                let disabled = DiagnosticsSettings(
                    defaults: defaults,
                    environment: [key: value],
                    isDebugBuild: true,
                    rootDirectory: rootDirectory
                )
                XCTAssertFalse(disabled.recordsRequests, "\(key)=\(value)")
            }
        }
    }

    func testDebugBuildUsesTheDirectoryVariable() throws {
        let defaults = try makeDefaults()
        let settings = DiagnosticsSettings(
            defaults: defaults,
            environment: ["MISN_DIAGNOSTICS_DIR": rootDirectory.path],
            isDebugBuild: true
        )
        let blankOverride = DiagnosticsSettings(
            defaults: defaults,
            environment: ["MISN_DIAGNOSTICS_DIR": " \t\n"],
            isDebugBuild: true
        )

        XCTAssertEqual(settings.rootDirectory.path, rootDirectory.path)
        XCTAssertEqual(
            settings.requestsDirectory.path, "\(rootDirectory.path)/requests"
        )
        XCTAssertEqual(blankOverride.rootDirectory.path, defaultRootPath)
    }

    private func makeDefaults() throws -> UserDefaults {
        try XCTUnwrap(UserDefaults(suiteName: suiteName))
    }

    private func makeSettings() throws -> DiagnosticsSettings {
        DiagnosticsSettings(
            defaults: try makeDefaults(),
            environment: [:],
            isDebugBuild: false,
            rootDirectory: rootDirectory
        )
    }
}
