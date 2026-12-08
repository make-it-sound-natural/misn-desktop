import XCTest
@testable import Make_It_Sound_Natural

/// Checks what shortcut failures write to the diagnostics log.
final class ShortcutHandlerLogTests: XCTestCase {
    private let appLog = TemporaryAppLog()

    override func setUpWithError() throws {
        try super.setUpWithError()
        try appLog.install()
    }

    override func tearDown() {
        appLog.remove()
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

        let log = try appLog.read()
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

        let log = try appLog.read()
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
}
