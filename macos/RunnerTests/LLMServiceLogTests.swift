import XCTest
@testable import Make_It_Sound_Natural

/// Checks what a rewrite writes to the diagnostics log.
final class LLMServiceLogTests: XCTestCase {
    private let appLog = TemporaryAppLog()

    override func setUpWithError() throws {
        try super.setUpWithError()
        try appLog.install()
    }

    override func tearDown() {
        appLog.remove()
        super.tearDown()
    }

    func testSuccessfulRewriteLogsNoTextPromptAnswerOrKey() throws {
        let selectedText = "marker-selected-text"
        let manualContext = "marker-manual-context"
        let customPrompt = "marker-custom-prompt"
        let profileInstruction = "marker-profile-instruction"
        let windowTitle = "marker-window-title"
        let textBefore = "marker-text-before-selection"
        let primaryKey = "marker-primary-key"
        let routerKey = "marker-router-key"
        let messagesKey = "marker-messages-key"
        let customKey = "marker-custom-key"
        let answer = "marker-rewritten-answer"
        var appContext = AccessibilityContext(
            mode: .field, appName: nil, bundleId: nil
        )
        appContext.windowTitle = windowTitle
        appContext.textBeforeSelection = textBefore
        let config = LLMService.Configuration(
            provider: AppDefaults.openAiProvider,
            apiKey: primaryKey,
            openRouterApiKey: routerKey,
            anthropicApiKey: messagesKey,
            customProviderApiKey: customKey,
            customProviderBaseUrl: nil,
            model: "stub-model",
            customPrompt: customPrompt,
            context: manualContext,
            targetProfileInstruction: profileInstruction,
            screenshotAttachment: nil,
            accessibilityContext: appContext
        )

        let result = run(
            status: 200, body: successBody(answer: answer), config: config,
            text: selectedText
        )

        XCTAssertEqual(result.variantOrError, answer)
        let log = try readLog(excluding: [
            selectedText, manualContext, customPrompt, profileInstruction,
            windowTitle, textBefore, primaryKey, routerKey, messagesKey,
            customKey, answer
        ])
        XCTAssertTrue(log.contains("[LLMService] HTTP Status Code: 200"))
    }

    func testProviderErrorLogsItsStatusAndNoBodyKeyOrHost() throws {
        let key = "marker-rejected-key"
        let host = "marker-provider-host.test"
        let marker = "marker-provider-message-é"
        let message = "\(marker): \(key)"
        let body = #"{"error":{"message":"\#(message)"}}"#

        let result = run(status: 401, body: body, config: config(
            provider: "custom-stub", baseUrl: "https://\(host)/v1", key: key
        ))

        XCTAssertNil(result.content)
        XCTAssertEqual(result.variantOrError, "\(marker): [redacted]")
        let log = try readLog(excluding: [key, host, marker])
        XCTAssertTrue(log.contains("[LLMService] HTTP Status Code: 401"))
        XCTAssertTrue(log.contains(
            "[LLMService] Rewrite failed (reason: auth, provider: custom-stub)"
        ))
        XCTAssertTrue(log.contains("API error body: \(body.utf8.count) bytes"))
    }

    func testNetworkErrorLogsItsCodeAndNoErrorText() throws {
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.protocolClasses = [RejectedCertificateURLProtocol.self]
        let session = URLSession(configuration: sessionConfig)
        defer { session.invalidateAndCancel() }
        let service = LLMService(session: session)
        let host = RejectedCertificateURLProtocol.host

        let result = processTextAndWait(service, config: config(
            provider: "custom-stub", baseUrl: "https://\(host)/v1"
        ))

        XCTAssertNil(result.content)
        let message = try XCTUnwrap(result.variantOrError)
        XCTAssertTrue(message.contains(host))
        let log = try readLog(excluding: [host])
        XCTAssertTrue(log.contains("NSURLErrorDomain -1202"))
    }

    func testRefusalLogsNoRefusalText() throws {
        let marker = "marker-refusal-text"
        let body = #"""
        {"status":"completed","output":[{"type":"message","content":[
          {"type":"refusal","refusal":"\#(marker)"}
        ]}]}
        """#

        let result = run(status: 200, body: body, config: config())

        XCTAssertNil(result.content)
        let message = try XCTUnwrap(result.variantOrError)
        XCTAssertTrue(message.contains(marker))
        let log = try readLog(excluding: [marker])
        XCTAssertTrue(log.contains(
            "response not usable (message length: \(message.count))"
        ))
    }

    func testUnexpectedAnswerLogsItsSizeAndNoBody() throws {
        let cases = [
            (AppDefaults.openAiProvider, "OpenAIResponsesFormat",
             "marker-unexpected-responses-é"),
            (AppDefaults.anthropicProvider, "AnthropicMessagesFormat",
             "marker-unexpected-messages-日")
        ]
        for (provider, category, marker) in cases {
            let body = #"{"unexpected":"\#(marker)"}"#

            let result = run(
                status: 200, body: body, config: config(provider: provider)
            )

            XCTAssertNil(result.content)
            let log = try readLog(excluding: [marker])
            XCTAssertTrue(log.contains(
                "[\(category)] Error: Unexpected response body: " +
                "\(body.utf8.count) bytes"
            ))
        }
    }

    func testUnreadableChatAnswerLogsItsSizeAndNoText() throws {
        let marker = "marker-unreadable-answer-日"
        let body = #"{"choices":[{"message":{"content":"[\"\#(marker)\"]"}}]}"#

        let result = run(
            status: 200, body: body, config: config(provider: "custom-stub")
        )

        XCTAssertNil(result.content)
        let log = try readLog(excluding: [marker])
        XCTAssertTrue(log.contains(
            "[ChatCompletionsFormat] Error: Unexpected answer: " +
            "\(marker.utf8.count + 4) bytes"
        ))
    }

    func testTheLogSaysHowAChatAnswerWasReadAndWhatFailed() throws {
        for (answer, line) in [
            (#"{\"balanced\":\"secret\"}"#, "[LooseVariantsReader] " +
                "Read as broken object, " +
                "blank variants: casual, formal, concise"),
            (#"---BALANCED---\nsecret\n---CASUAL---\nsecret"#,
             "Read as marker lines, blank variants: formal, concise"),
            ("secret", "[LooseVariantsReader] Read as plain text"),
            (#"{\"balanced\":\"\"}"#,
             "[ChatCompletionsFormat] Error: Empty rewrite: 15 bytes")
        ] {
            _ = run(
                status: 200,
                body: #"{"choices":[{"message":{"content":"\#(answer)"}}]}"#,
                config: config(provider: "custom-stub")
            )

            XCTAssertTrue(try readLog(excluding: ["secret"]).contains(line))
        }
    }

    func testUnparseableChatCompletionLogsItsShapeAndNoValues() throws {
        let type = "marker-unrecognized-type"
        let value = "marker-unrecognized-content"
        let body = #"""
        {"output":[{"type":"\#(type)","content":[{"unknown":"\#(value)"}]}]}
        """#

        let result = run(
            status: 200, body: body, config: config(provider: "custom-stub")
        )

        XCTAssertNil(result.content)
        let log = try readLog(excluding: [type, value])
        XCTAssertTrue(log.contains(
            "[LLMResponseParser] ❌ All parsing strategies failed"
        ))
        XCTAssertTrue(log.contains(
            "[ChatCompletionsFormat] Error: Could not parse response"
        ))
        XCTAssertTrue(log.contains("output[0].type length: \(type.count)"))
    }

    func testUnwritableLogFolderDoesNotChangeTheRewrite() throws {
        let body = successBody(answer: "marker-success-despite-write-failure")
        let config = config()
        let sink = AppLog.sharedSink
        AppLog.sharedSink = nil
        let baseline = run(status: 200, body: body, config: config)
        AppLog.sharedSink = sink

        try FileManager.default.removeItem(at: appLog.rootDirectory)
        let obstruction = URL(fileURLWithPath: appLog.rootDirectory.path)
        try Data().write(to: obstruction, options: .atomic)
        let result = run(status: 200, body: body, config: config)

        appLog.drain()
        XCTAssertTrue(appLog.writeFailed)
        XCTAssertNotNil(baseline.content)
        XCTAssertEqual(result.content, baseline.content)
        XCTAssertEqual(result.variantOrError, baseline.variantOrError)
    }

    private func run(
        status: Int,
        body: String,
        config: LLMService.Configuration,
        text: String = "Selected text"
    ) -> LLMProcessResult {
        let transport = ScriptedLLMTransport(responses: [(status, body)])
        defer { transport.invalidate() }
        let service = LLMService(
            environment: ["MISN_LOG_FULL_LLM_CONTEXT": "1"],
            session: transport.session
        )
        return processTextAndWait(service, text: text, config: config)
    }

    private func config(
        provider: String = AppDefaults.openAiProvider,
        baseUrl: String = "https://example.test/v1",
        key: String = "stub-key"
    ) -> LLMService.Configuration {
        .init(
            provider: provider, apiKey: key, openRouterApiKey: "",
            anthropicApiKey: key, customProviderApiKey: key,
            customProviderBaseUrl: baseUrl, model: "stub-model",
            customPrompt: nil, context: nil, targetProfileInstruction: nil,
            screenshotAttachment: nil, accessibilityContext: nil
        )
    }

    private func successBody(answer: String) -> String {
        let variants = #"{\"balanced\":\"\#(answer)\",\"casual\":\"\","# +
            #"\"formal\":\"\",\"concise\":\"\"}"#
        return #"""
        {"status":"completed","output":[{"type":"message","content":[{
          "type":"output_text","text":"\#(variants)"
        }]}]}
        """#
    }

    private func readLog(excluding markers: [String]) throws -> String {
        let log = try appLog.read()
        for marker in markers {
            XCTAssertFalse(log.contains(marker), "Log contains \(marker)")
        }
        return log
    }
}

/// Fails the session with an error whose description includes the endpoint.
private final class RejectedCertificateURLProtocol: URLProtocol {
    static let host = "marker-certificate-host.test"

    override static func canInit(with request: URLRequest) -> Bool { true }

    override static func canonicalRequest(
        for request: URLRequest
    ) -> URLRequest {
        request
    }

    override func startLoading() {
        let error = NSError(
            domain: NSURLErrorDomain,
            code: -1202,
            userInfo: [
                NSLocalizedDescriptionKey: "Untrusted host: \(Self.host)"
            ]
        )
        client?.urlProtocol(self, didFailWithError: error)
    }

    override func stopLoading() {}
}
