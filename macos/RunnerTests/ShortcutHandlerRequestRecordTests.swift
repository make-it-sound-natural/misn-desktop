import XCTest
@testable import Make_It_Sound_Natural

/// Exercises request recording through the shortcut's configuration error.
final class ShortcutHandlerRequestRecordTests: XCTestCase {
    func testFailedShortcutRequestRecordsItsCaptureAndTheError() throws {
        let suiteName = "\(Self.self).\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        let fileManager = FileManager.default
        let root = fileManager.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            try? fileManager.removeItem(at: root)
        }
        let queue = DispatchQueue(label: suiteName)
        let settings = DiagnosticsSettings(
            defaults: defaults, environment: [:], isDebugBuild: false,
            rootDirectory: root
        )
        try settings.setEnabled(true)
        let handler = ShortcutHandler(
            methodChannelHandler: nil,
            statusBubble: MockStatusBubble(),
            requestRecorder: RequestRecorder(settings: settings, queue: queue)
        )
        let context = AccessibilityContext(
            mode: .field, appName: "Editor", bundleId: "com.example.editor"
        )
        let result = AccessibilityContextResult.usable(context)
        let decision = ContextSourcePolicy.decide(
            accessibility: result, screenshotMode: .off
        )
        let capture = RequestCapture(
            result: result, decision: decision, screenshotTaken: false
        )
        handler.startLlmProcessing(
            selectedText: "Check the draft.",
            defaultVariant: AppDefaults.variant,
            config: emptyKeyConfiguration,
            previousClipboard: nil,
            capture: capture
        )

        queue.sync {}
        let files = try fileManager.contentsOfDirectory(
            at: settings.requestsDirectory, includingPropertiesForKeys: nil
        )
        XCTAssertEqual(files.count, 1)
        let file = try XCTUnwrap(files.first)
        XCTAssertTrue(file.lastPathComponent.hasSuffix("-shortcut.json"))
        let data = try Data(contentsOf: file)
        let record = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        let savedCapture = try XCTUnwrap(record["capture"] as? [String: Any])
        XCTAssertEqual(savedCapture["mode"] as? String, context.mode.rawValue)
        XCTAssertEqual(record["response"] as? [String: String], [
            "error": "Add an API key for the selected provider in Settings."
        ])
    }

    /// The empty key makes the service finish before making a network request.
    private var emptyKeyConfiguration: LLMService.Configuration {
        LLMService.Configuration(
            provider: AppDefaults.openAiProvider,
            apiKey: "",
            openRouterApiKey: "",
            customProviderApiKey: "",
            customProviderBaseUrl: nil,
            model: "test-model",
            customPrompt: nil,
            context: nil,
            targetProfileInstruction: nil,
            screenshotAttachment: nil,
            accessibilityContext: nil
        )
    }
}
