import XCTest
@testable import Make_It_Sound_Natural

/// Checks what shortcut failures write to the diagnostics log.
final class ShortcutHandlerLogTests: XCTestCase {
    private let suiteName = "ShortcutHandlerLogTests.\(UUID().uuidString)"
    private let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let queue = DispatchQueue(label: "ShortcutHandlerLogTests")
    private var logWriteFailed = false

    override func setUpWithError() throws {
        try super.setUpWithError()
        let settings = DiagnosticsSettings(
            defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)),
            environment: [:],
            isDebugBuild: false,
            rootDirectory: rootDirectory
        )
        try settings.setEnabled(true)
        AppLog.sharedSink = LogFileSink(
            settings: settings,
            queue: queue,
            reportFailure: { [weak self] _ in self?.logWriteFailed = true }
        )
    }

    override func tearDown() {
        AppLog.sharedSink = nil
        queue.sync {}
        UserDefaults(suiteName: suiteName)?
            .removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: rootDirectory)
        super.tearDown()
    }

    func testProviderErrorTextNeverReachesTheLog() throws {
        let marker = "marker-provider-error"
        let provider = AppDefaults.openAiProvider
        let handler = makeHandler()

        handler.llmService(
            LLMService(),
            didFailWithError: marker,
            isAuthenticationFailure: true,
            provider: provider
        )

        let log = try readLog()
        XCTAssertTrue(log.contains(
            "[ShortcutHandler] LLM service reported an error " +
            "(auth failure: true, provider: \(provider))"
        ))
        XCTAssertFalse(log.contains(marker))
    }

    func testFailedShortcutRunLogsNoSelectedText() throws {
        let marker = "marker-shortcut-selected-text"
        let config = LLMService.Configuration(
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
        let handler = makeHandler()

        handler.startLlmProcessing(
            selectedText: marker,
            defaultVariant: AppDefaults.variant,
            config: config,
            previousClipboard: nil,
            capture: nil
        )

        let log = try readLog()
        XCTAssertTrue(log.contains("[ShortcutHandler] LLM request failed\n"))
        XCTAssertTrue(log.contains("[LLMService] Using provider:"))
        XCTAssertFalse(log.contains(marker))
    }

    private func makeHandler() -> ShortcutHandler {
        ShortcutHandler(
            methodChannelHandler: nil,
            statusBubble: MockStatusBubble(),
            requestRecorder: nil
        )
    }

    /// Drains writes queued before the shortcut failure was reported.
    private func readLog() throws -> String {
        queue.sync {}
        XCTAssertFalse(logWriteFailed)
        let file = rootDirectory.appendingPathComponent(LogFileSink.fileName)
        return try String(contentsOf: file, encoding: .utf8)
    }
}
