import XCTest
@testable import Make_It_Sound_Natural

/// Exercises request recording through the recorder and its handles.
final class RequestRecorderTests: XCTestCase {
    private let suiteName = "RequestRecorderTests.\(UUID().uuidString)"
    private let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let queue = DispatchQueue(label: "RequestRecorderTests")
    private let fileManager = FileManager.default
    private let firstRecord = "2026-11-24T10-15-02.123Z-rewrite.json"
    private var requestsDirectory: URL {
        rootDirectory.appendingPathComponent("requests", isDirectory: true)
    }

    override func tearDown() {
        queue.sync {}
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? fileManager.removeItem(at: rootDirectory)
        super.tearDown()
    }

    func testSwitchOffReturnsNoHandleAndWritesNothing() throws {
        let recorder = makeRecorder(settings: try makeSettings())

        XCTAssertNil(recorder.begin(makeRequest()))

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: rootDirectory.path))
    }

    func testSwitchAloneRecordsInAReleaseBuild() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())

        XCTAssertNotNil(recorder.begin(makeRequest()))

        XCTAssertEqual(try fileNames(), [firstRecord])
        let record = try json(named: firstRecord)
        XCTAssertEqual(
            record["app"] as? [String: String],
            ["version": "1.2.3", "build": "42", "bundleId": "example.test"]
        )
        XCTAssertEqual(record["source"] as? String, "rewrite")
        XCTAssertEqual(
            record["startedAt"] as? String, "2026-11-24T10:15:02.123Z"
        )
        XCTAssertEqual(
            record["request"] as? [String: String],
            [
                "provider": AppDefaults.openAiProvider,
                "model": "example",
                "reasoningEffort": "medium",
                "requestSpeed": "fast",
                "systemPrompt": "Rewrite / preserve meaning.",
                "userText": "Check the draft."
            ]
        )
        XCTAssertNil(record["capture"])
        XCTAssertNil(record["response"])
    }

    func testDebugVariableRecordsWithoutTheSwitch() throws {
        let settings = DiagnosticsSettings(
            defaults: try makeDefaults(),
            environment: [
                "MISN_SAVE_ACCESSIBILITY_CONTEXT": "1",
                "MISN_DIAGNOSTICS_DIR": rootDirectory.path
            ],
            isDebugBuild: true
        )
        let recorder = makeRecorder(settings: settings)
        XCTAssertFalse(settings.isEnabled)

        XCTAssertNotNil(recorder.begin(makeRequest()))

        XCTAssertEqual(try fileNames(), [firstRecord])
    }

    func testShortcutRecordCarriesItsCapture() throws {
        let context = AccessibilityContext(
            mode: .field,
            appName: "Notes",
            bundleId: "com.apple.Notes"
        )
        let result = AccessibilityContextResult.usable(context)
        let capture = RequestCapture(
            result: result,
            decision: ContextSourcePolicy.decide(
                accessibility: result,
                screenshotMode: .off
            ),
            screenshotTaken: false
        )
        let recorder = makeRecorder(settings: try makeEnabledSettings())

        XCTAssertNotNil(recorder.begin(makeRequest(
            origin: .shortcut(capture: capture)
        )))

        let names = try fileNames()
        XCTAssertEqual(names, ["2026-11-24T10-15-02.123Z-shortcut.json"])
        let record = try json(named: XCTUnwrap(names.first))
        let encodedCapture = try XCTUnwrap(record["capture"] as? [String: Any])
        XCTAssertEqual(record["source"] as? String, "shortcut")
        XCTAssertEqual(encodedCapture["mode"] as? String, "field")
    }

    func testFinishAndPastedVariantUpdateTheSameFile() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let handle = try XCTUnwrap(recorder.begin(makeRequest()))
        let initial = try json(named: firstRecord)

        handle.finish(content: "All variants.", error: nil)
        handle.setPastedVariant("Balanced")

        XCTAssertEqual(try fileNames(), [firstRecord])
        let record = try json(named: firstRecord)
        XCTAssertEqual(
            record["request"] as? [String: String],
            initial["request"] as? [String: String]
        )
        XCTAssertEqual(
            record["response"] as? [String: String],
            ["fullContent": "All variants.", "pastedVariant": "Balanced"]
        )
    }

    func testFinishWithAnErrorRecordsItWithoutContent() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let handle = try XCTUnwrap(recorder.begin(makeRequest()))

        handle.finish(content: nil, error: "timeout")

        let record = try json(named: firstRecord)
        XCTAssertEqual(record["response"] as? [String: String], [
            "error": "timeout"
        ])
    }

    func testTwoRequestsInFlightEachCompleteTheirOwnRecord() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let first = try XCTUnwrap(
            recorder.begin(makeRequest(userText: "First"))
        )
        let second = try XCTUnwrap(
            recorder.begin(makeRequest(userText: "Second"))
        )

        second.finish(content: "Second answer", error: nil)
        first.finish(content: "First answer", error: nil)

        let files = try fileNames()
        XCTAssertEqual(files.count, 2)
        let records = try files.map { try json(named: $0) }
        XCTAssertEqual(records.map {
            ($0["request"] as? [String: String])?["userText"]
        }, ["First", "Second"])
        XCTAssertEqual(records.map {
            ($0["response"] as? [String: String])?["fullContent"]
        }, ["First answer", "Second answer"])
    }

    func testScreenshotIsSavedUnderTheRecordsNameAndNamedInIt() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let bytes = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let screenshot = LLMService.ScreenshotAttachment(
            mimeType: "image/jpeg",
            base64Data: bytes.base64EncodedString()
        )

        XCTAssertNotNil(recorder.begin(makeRequest(screenshot: screenshot)))

        let screenshotName = "2026-11-24T10-15-02.123Z-rewrite.jpg"
        XCTAssertEqual(try fileNames(), [screenshotName, firstRecord])
        let record = try json(named: firstRecord)
        let request = try XCTUnwrap(record["request"] as? [String: String])
        XCTAssertEqual(request["screenshotFile"], screenshotName)
        let url = requestsDirectory.appendingPathComponent(screenshotName)
        XCTAssertEqual(try Data(contentsOf: url), bytes)
    }

    func testUndecodableScreenshotLeavesTheRecordWithoutAScreenshotFile()
        throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let screenshot = LLMService.ScreenshotAttachment(
            mimeType: "image/jpeg",
            base64Data: "invalid base64!"
        )

        XCTAssertNotNil(recorder.begin(makeRequest(screenshot: screenshot)))

        XCTAssertEqual(try fileNames(), [firstRecord])
        let record = try json(named: firstRecord)
        let request = try XCTUnwrap(record["request"] as? [String: String])
        XCTAssertNil(request["screenshotFile"])
    }

    func testTwentyFirstRequestRemovesTheOldestRecordAndItsScreenshot() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let screenshot = LLMService.ScreenshotAttachment(
            mimeType: "image/jpeg",
            base64Data: Data([0xFF, 0xD8, 0xFF, 0xD9]).base64EncodedString()
        )
        let first = try XCTUnwrap(
            recorder.begin(makeRequest(screenshot: screenshot))
        )
        for _ in 0..<19 {
            XCTAssertNotNil(recorder.begin(makeRequest()))
        }
        let screenshotName = "2026-11-24T10-15-02.123Z-rewrite.jpg"
        let beforePruning = try fileNames()
        XCTAssertEqual(beforePruning.count, 21)
        XCTAssertTrue(beforePruning.contains(firstRecord))
        XCTAssertTrue(beforePruning.contains(screenshotName))

        XCTAssertNotNil(recorder.begin(makeRequest()))
        queue.sync {}
        first.finish(content: "Late answer", error: nil)

        let retained = try fileNames()
        XCTAssertEqual(retained.count, 20)
        XCTAssertTrue(retained.allSatisfy { $0.hasSuffix(".json") })
        XCTAssertFalse(retained.contains(firstRecord))
    }

    func testTurningTheSwitchOffKeepsFilesAndLetsABegunRecordFinish() throws {
        let settings = try makeEnabledSettings()
        let recorder = makeRecorder(settings: settings)
        let handle = try XCTUnwrap(recorder.begin(makeRequest()))

        try settings.setEnabled(false)
        handle.finish(content: "Finished after turning off.", error: nil)
        XCTAssertNil(recorder.begin(makeRequest()))

        XCTAssertEqual(try fileNames(), [firstRecord])
        let record = try json(named: firstRecord)
        XCTAssertEqual(
            record["response"] as? [String: String],
            ["fullContent": "Finished after turning off."]
        )
    }

    func testDeleteAllRemovesTheRequestsFolderOnly() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let sibling = rootDirectory.appendingPathComponent("keep.txt")
        let data = Data("Keep this file.".utf8)
        try data.write(to: sibling)
        XCTAssertNotNil(recorder.begin(makeRequest()))
        XCTAssertEqual(try fileNames(), [firstRecord])

        try recorder.deleteAll()
        try recorder.deleteAll()

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: requestsDirectory.path))
        XCTAssertEqual(try Data(contentsOf: sibling), data)
    }

    func testLateFinishDoesNotRestoreADeletedRecord() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        let handle = try XCTUnwrap(recorder.begin(makeRequest()))

        try recorder.deleteAll()
        handle.finish(content: "Late answer", error: nil)

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: requestsDirectory.path))
    }

    func testWriteFailureLeavesTheHandleInert() throws {
        let recorder = makeRecorder(settings: try makeEnabledSettings())
        try fileManager.removeItem(at: rootDirectory)
        let obstruction = Data("Blocked".utf8)
        let file = URL(fileURLWithPath: rootDirectory.path)
        try obstruction.write(to: file, options: .atomic)

        let handle = try XCTUnwrap(recorder.begin(makeRequest()))
        handle.finish(content: "Answer", error: nil)
        handle.setPastedVariant("Balanced")

        queue.sync {}
        XCTAssertEqual(try Data(contentsOf: file), obstruction)
        try fileManager.removeItem(at: rootDirectory)
        try fileManager.createDirectory(
            at: rootDirectory, withIntermediateDirectories: true
        )
        handle.finish(content: "Another answer", error: nil)
        handle.setPastedVariant("Balanced")

        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: requestsDirectory.path))

        XCTAssertNotNil(recorder.begin(makeRequest()))

        let files = try fileNames()
        XCTAssertEqual(files.count, 1)
        let record = try json(named: XCTUnwrap(files.first))
        XCTAssertNil(record["response"])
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

    private func makeEnabledSettings() throws -> DiagnosticsSettings {
        let settings = try makeSettings()
        try settings.setEnabled(true)
        return settings
    }

    private func makeRecorder(
        settings: DiagnosticsSettings
    ) -> RequestRecorder {
        var timestamp = Date(timeIntervalSince1970: 1_795_515_302.123)
        return RequestRecorder(
            settings: settings,
            app: AppBuildInfo(
                version: "1.2.3", build: "42", bundleId: "example.test"
            ),
            queue: queue,
            now: {
                let current = timestamp
                timestamp.addTimeInterval(1)
                return current
            }
        )
    }

    private func makeRequest(
        origin: RequestOrigin = .rewrite,
        userText: String = "Check the draft.",
        screenshot: LLMService.ScreenshotAttachment? = nil
    ) -> RecordedRequest {
        RecordedRequest(
            origin: origin,
            provider: AppDefaults.openAiProvider,
            model: "example",
            reasoningEffort: .medium,
            requestSpeed: .fast,
            systemPrompt: "Rewrite / preserve meaning.",
            userText: userText,
            screenshot: screenshot
        )
    }

    private func fileNames() throws -> [String] {
        queue.sync {}
        return try fileManager.contentsOfDirectory(
            atPath: requestsDirectory.path
        ).sorted()
    }

    private func json(named name: String) throws -> [String: Any] {
        queue.sync {}
        let data = try Data(
            contentsOf: requestsDirectory.appendingPathComponent(name)
        )
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }
}
