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
            capture: nil
        )

        let log = try appLog.read()
        XCTAssertTrue(log.contains("[ShortcutHandler] LLM request failed\n"))
        XCTAssertTrue(log.contains("[LLMService] Using provider:"))
        XCTAssertFalse(log.contains(marker))
    }

    /// Otherwise nobody finds out why "the shortcut does nothing".
    func testLogsWhyAShortcutHasFailedButNotTheMessage() throws {
        let marker = "marker-failure-message"
        let handler = makeHandler(hasAccess: false)

        handler.captureContext(replace: true)
        handler.report(RewriteFailure(reason: .limit, message: marker))
        handler.askForSetup(RewriteFailure(reason: .setup, message: marker))

        let log = try appLog.read()
        for reason in ["access", "limit", "setup"] {
            XCTAssertTrue(
                log.contains("[ShortcutHandler] Shortcut failed: \(reason)\n"), reason
            )
        }
        XCTAssertFalse(log.contains(marker))
    }

    private func makeHandler(hasAccess: Bool = true) -> ShortcutHandler {
        ShortcutHandler(
            methodChannelHandler: nil,
            statusBubble: MockStatusBubble(),
            requestRecorder: nil,
            hasAccess: { hasAccess },
            comeForward: DelayedCall { _, _ in }
        )
    }
}
