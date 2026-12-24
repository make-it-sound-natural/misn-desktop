import XCTest
@testable import Make_It_Sound_Natural

/// Exercises request recording through the service and its completion.
final class LLMServiceRequestRecordTests: XCTestCase {
    private let suiteName = "LLMServiceRequestRecordTests.\(UUID().uuidString)"
    private let rootDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private let queue = DispatchQueue(label: "LLMServiceRequestRecordTests")
    private let fileManager = FileManager.default
    private let success = #"""
    {
      "status": "completed",
      "output": [{"type": "message", "content": [{
        "type": "output_text",
        "text":
      "{\"balanced\":\"b\",\"casual\":\"c\",\"formal\":\"f\",\"concise\":\"n\"}"
      }]}]
    }
    """#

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

    func testUnconfiguredProviderDoesNotUseAnotherProvidersKey() throws {
        let transport = makeTransport()
        let service = try makeService(transport: transport)
        let result = processTextAndWait(
            service, config: config(provider: AppDefaults.apiProvider)
        )

        XCTAssertTrue(transport.requests.isEmpty)
        XCTAssertNil(result.content)
        XCTAssertEqual(result.variantOrError, "Choose a provider and model in Settings.")
    }

    func testRewriteRequestWritesARecordWithPromptTextAndAnswer() throws {
        let transport = makeTransport()
        let service = try makeService(transport: transport)
        let text = "Check the draft."
        let configuration = config()

        let result = processTextAndWait(
            service, text: text, config: configuration
        )

        let record = try singleRecord()
        let request = try XCTUnwrap(record["request"] as? [String: String])
        let body = try jsonBody(XCTUnwrap(transport.requests.first))
        let sentPrompt = try XCTUnwrap(body["instructions"] as? String)
        let expectedPrompt = service.buildFinalSystemInstructions(
            text: text, config: configuration
        )
        XCTAssertEqual(record["source"] as? String, "rewrite")
        XCTAssertEqual(request["systemPrompt"], sentPrompt)
        XCTAssertEqual(request, [
            "systemPrompt": expectedPrompt,
            "userText": text,
            "provider": configuration.provider,
            "model": configuration.model,
            "reasoningEffort": configuration.reasoningEffort.rawValue,
            "requestSpeed": configuration.requestSpeed.rawValue
        ])
        XCTAssertEqual(record["response"] as? [String: String], [
            "fullContent": try XCTUnwrap(result.content)
        ])
        XCTAssertNil(record["capture"])
    }

    func testShortcutRequestCarriesTheCaptureAndTheAppContextInThePrompt()
        throws {
        let service = try makeService(transport: makeTransport())
        var context = AccessibilityContext(
            mode: .field, appName: "Notes", bundleId: "com.apple.Notes"
        )
        context.textBeforeSelection = "The draft says: "
        let result = AccessibilityContextResult.usable(context)
        let decision = ContextSourcePolicy.decide(
            accessibility: result, screenshotMode: .off
        )
        let capture = RequestCapture(
            result: result, decision: decision, screenshotTaken: false
        )

        let answer = processTextAndWait(
            service,
            config: config(accessibilityContext: decision.accessibilityContext),
            origin: .shortcut(capture: capture)
        )

        let record = try singleRecord()
        let savedCapture = try XCTUnwrap(record["capture"] as? [String: Any])
        let request = try XCTUnwrap(record["request"] as? [String: String])
        let response = try XCTUnwrap(record["response"] as? [String: String])
        let prompt = try XCTUnwrap(request["systemPrompt"])
        let block = try XCTUnwrap(PromptTemplates.appContextSection(context))
        XCTAssertEqual(record["source"] as? String, "shortcut")
        XCTAssertEqual(savedCapture["appContext"] as? String, block)
        XCTAssertTrue(prompt.contains(block))
        XCTAssertEqual(response["fullContent"], try XCTUnwrap(answer.content))
    }

    func testShortcutRequestWithoutACaptureHasNoCaptureSection() throws {
        let service = try makeService(transport: makeTransport())
        let text = "Check the draft."
        let configuration = config()

        let result = processTextAndWait(
            service, text: text, config: configuration,
            origin: .shortcut(capture: nil)
        )

        let record = try singleRecord()
        let request = try XCTUnwrap(record["request"] as? [String: String])
        XCTAssertEqual(record["source"] as? String, "shortcut")
        XCTAssertNil(record["capture"])
        XCTAssertEqual(
            request["systemPrompt"],
            service.buildFinalSystemInstructions(
                text: text, config: configuration
            )
        )
        XCTAssertEqual(record["response"] as? [String: String], [
            "fullContent": try XCTUnwrap(result.content)
        ])
    }

    func testScreenshotSentWithTheRequestIsSavedNextToTheRecord() throws {
        let transport = makeTransport()
        let service = try makeService(transport: transport)
        let bytes = Data([0xFF, 0xD8, 0xFF, 0xD9])
        let screenshot = LLMService.ScreenshotAttachment(
            mimeType: "image/jpeg", base64Data: bytes.base64EncodedString()
        )

        _ = processTextAndWait(
            service, config: config(screenshot: screenshot),
            origin: .shortcut(capture: nil)
        )

        let sent = try jsonBody(XCTUnwrap(transport.requests.first))
        let input = try XCTUnwrap(sent["input"] as? [[String: Any]])
        let userMessage = try XCTUnwrap(input.first)
        let parts = try XCTUnwrap(userMessage["content"] as? [[String: String]])
        XCTAssertEqual(
            parts.first { $0["type"] == "input_image" }?["image_url"],
            screenshot.dataURL
        )
        let record = try singleRecord()
        let request = try XCTUnwrap(record["request"] as? [String: String])
        let files = try requestFiles()
        let json = try XCTUnwrap(files.first { $0.pathExtension == "json" })
        let jpg = json.deletingPathExtension().appendingPathExtension("jpg")
        XCTAssertEqual(
            files.map(\.lastPathComponent).sorted(),
            [jpg.lastPathComponent, json.lastPathComponent]
        )
        XCTAssertEqual(request["screenshotFile"], jpg.lastPathComponent)
        XCTAssertEqual(try Data(contentsOf: jpg), bytes)
    }

    func testRecordNeverContainsKeysOrTheProviderBaseURL() throws {
        let marker = "private-marker"
        let transport = makeTransport(responses: [
            (200, #"{"choices":[{"message":{"content":"Rewritten text"}}]}"#)
        ])
        let service = try makeService(transport: transport)
        let configuration = customProviderConfig(marker: marker)

        let result = processTextAndWait(service, config: configuration)

        XCTAssertEqual(result.content, "Rewritten text")
        let sent = try XCTUnwrap(transport.requests.first)
        XCTAssertEqual(sent.url?.host, "\(marker).test")
        XCTAssertEqual(
            sent.value(forHTTPHeaderField: "Authorization"),
            "Bearer \(configuration.customProviderApiKey)"
        )
        let files = try requestFiles()
        XCTAssertEqual(files.map(\.pathExtension), ["json"])
        for file in files {
            let data = try Data(contentsOf: file)
            XCTAssertNil(data.range(of: Data(marker.utf8)))
        }
    }

    func testErrorTextThatRepeatsAKeyOrTheHostIsRecordedWithoutThem() throws {
        let marker = "private-marker"
        let configuration = customProviderConfig(marker: marker)
        let message = "Key \(configuration.customProviderApiKey) " +
            "was rejected by \(marker).test."
        let transport = makeTransport(responses: [
            (401, #"{"error":{"message":"\#(message)"}}"#)
        ])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(service, config: configuration)

        // The user knows the address, but must not find a key on the screen.
        let shown = "Key [redacted] was rejected by \(marker).test."
        XCTAssertEqual(result.failure?.message, shown)
        XCTAssertEqual(result.variantOrError, shown)
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "error": "Key [redacted] was rejected by [redacted]."
        ])
        for file in try requestFiles() {
            let data = try Data(contentsOf: file)
            XCTAssertNil(data.range(of: Data(marker.utf8)))
        }
    }

    func testLongErrorIsRecordedWholeWithAKeyAtTheDisplayCutRedacted()
        throws {
        let marker = "private-marker"
        let configuration = customProviderConfig(marker: marker)
        let limit = LLMErrorMessageParser.maxUserErrorLength
        let lead = String(repeating: "a", count: limit - 10) + " "
        let message = lead + configuration.customProviderApiKey + " rejected."
        let transport = makeTransport(responses: [
            (401, #"{"error":{"message":"\#(message)"}}"#)
        ])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(service, config: configuration)

        let shown = try XCTUnwrap(result.variantOrError)
        XCTAssertEqual(shown.count, limit)
        XCTAssertTrue(shown.hasPrefix(lead + "[red"))
        XCTAssertFalse(shown.contains(marker.prefix(4)))
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "error": lead + "[redacted] rejected."
        ])
    }

    func testHostInAnotherLetterCaseIsRedactedFromTheRecordedError() throws {
        let configuration = customProviderConfig(marker: "private-marker")
        let transport = makeTransport(responses: [
            (502, #"{"error":{"message":"No route to PRIVATE-MARKER.TEST."}}"#)
        ])
        let service = try makeService(transport: transport)

        _ = processTextAndWait(service, config: configuration)

        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "error": "No route to [redacted]."
        ])
    }

    func testRetryWithoutResponseFormatRecordsThePromptThatWasSent() throws {
        let transport = makeTransport(responses: [
            (400, #"{"error":{"message":"response_format is not supported"}}"#),
            (200, #"{"choices":[{"message":{"content":"Rewritten text"}}]}"#)
        ])
        let service = try makeService(transport: transport)
        let text = "Check the draft."
        let configuration = customProviderConfig(marker: "private-marker")

        _ = processTextAndWait(service, text: text, config: configuration)

        XCTAssertEqual(transport.requests.count, 2)
        let retry = try jsonBody(XCTUnwrap(transport.requests.last))
        let messages = try XCTUnwrap(retry["messages"] as? [[String: Any]])
        let sentPrompt = try XCTUnwrap(messages.first?["content"] as? String)
        let request = try XCTUnwrap(
            try singleRecord()["request"] as? [String: String]
        )
        XCTAssertNotEqual(sentPrompt, service.buildFinalSystemInstructions(
            text: text, config: configuration
        ))
        XCTAssertEqual(request["systemPrompt"], sentPrompt)
    }

    func testShortPlaceholderKeyStaysInTheRecordedErrorText() throws {
        let configuration = customProviderConfig(
            marker: "private-marker", customProviderApiKey: "1"
        )
        let message = "Model 1 refused \(configuration.apiKey) 1 time."
        let transport = makeTransport(responses: [
            (401, #"{"error":{"message":"\#(message)"}}"#)
        ])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(service, config: configuration)

        XCTAssertEqual(result.variantOrError, "Model 1 refused [redacted] 1 time.")
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "error": "Model 1 refused [redacted] 1 time."
        ])
    }

    func testFailedRequestRecordsTheProviderError() throws {
        let transport = makeTransport(responses: [
            (401, #"{"error":{"message":"The key was rejected."}}"#)
        ])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(service, config: config())

        let message = try XCTUnwrap(result.failure?.message)
        XCTAssertEqual(message, "The key was rejected.")
        XCTAssertEqual(result.variantOrError, message)
        XCTAssertNil(result.content)
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "error": message
        ])
    }

    func testAnswerThatCannotBeReadStaysInTheRecord() throws {
        let transport = makeTransport(responses: [
            (200, #"{"choices":[{"message":{"content":"{\"text\":\"b\"}"}}]}"#)
        ])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(
            service, config: customProviderConfig(marker: "private-marker")
        )

        XCTAssertNil(result.content)
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "fullContent": #"{"text":"b"}"#,
            "error": "The model returned an unexpected answer."
        ])
    }

    /// The cause of a blank variant is only in the answer itself.
    func testTheRecordKeepsAnAnswerThatWasNotTheObject() throws {
        let answer = #"{"balanced":"Say "hi", then go","casual":"c"}"#
        let content = String(
            data: try JSONEncoder().encode(answer), encoding: .utf8
        )
        let transport = makeTransport(responses: [(200, """
        {"choices":[{"message":{"content":\(try XCTUnwrap(content))}}]}
        """)])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(
            service, config: customProviderConfig(marker: "private-marker")
        )

        XCTAssertNotNil(result.content)
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "fullContent": answer
        ])

        result.record?.setError("The variant is blank.")
        // The record is written on a queue of its own.
        let isWritten = NSPredicate { [self] _, _ in
            let response = try? singleRecord()["response"] as? [String: String]
            return response == [
                "fullContent": answer, "error": "The variant is blank."
            ]
        }
        wait(for: [XCTNSPredicateExpectation(
            predicate: isWritten, object: nil
        )], timeout: 3)
    }

    func testABlankAnswerOfADirectProviderStaysInTheRecord() throws {
        let blank = #"{\"balanced\":\"\",\"casual\":\"\","# +
            #"\"formal\":\"\",\"concise\":\"\"}"#
        let transport = makeTransport(responses: [(200, #"""
        {"status":"completed","output":[{"type":"message","content":[{
          "type":"output_text","text":"\#(blank)"
        }]}]}
        """#)])
        let service = try makeService(transport: transport)

        let result = processTextAndWait(service, config: config())

        XCTAssertNil(result.content)
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "fullContent": "---BALANCED---\n\n\n---CASUAL---\n\n\n" +
                "---FORMAL---\n\n\n---CONCISE---\n",
            "error": "The model returned an empty rewrite."
        ])
    }

    func testConfigurationErrorFinishesTheRecordWithThatError() throws {
        let transport = makeTransport(responses: [])
        let service = try makeService(transport: transport)
        let configuration = config(apiKey: "")
        let text = "Check the draft."
        var result: LLMProcessResult?

        service.processText(
            text, config: configuration, origin: .rewrite
        ) { content, error, record in
            result = LLMProcessResult(
                content: content, variantOrError: error, record: record
            )
        }

        let completed = try XCTUnwrap(result)
        XCTAssertTrue(transport.requests.isEmpty)
        XCTAssertNotNil(completed.record)
        XCTAssertNil(completed.content)
        let message = "Add an API key for the selected provider in Settings."
        XCTAssertEqual(completed.variantOrError, message)
        let record = try singleRecord()
        let request = try XCTUnwrap(record["request"] as? [String: String])
        XCTAssertEqual(
            request["systemPrompt"],
            service.buildFinalSystemInstructions(
                text: text, config: configuration
            )
        )
        XCTAssertEqual(record["response"] as? [String: String], [
            "error": message
        ])
    }

    func testRetryWithAReducedFormatIsOneRecord() throws {
        let rejection = #"""
        {"error":{"param":"reasoning","code":"unsupported_parameter"}}
        """#
        let transport = makeTransport(responses: [
            (400, rejection), (200, success)
        ])
        let service = try makeService(transport: transport)

        let configuration = config()
        let result = processTextAndWait(service, config: configuration)

        XCTAssertEqual(transport.requests.count, 2)
        let original = try jsonBody(XCTUnwrap(transport.requests.first))
        let retry = try jsonBody(XCTUnwrap(transport.requests.last))
        XCTAssertEqual(
            original["reasoning"] as? [String: String],
            ["effort": configuration.reasoningEffort.rawValue]
        )
        XCTAssertNil(retry["reasoning"])
        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "fullContent": try XCTUnwrap(result.content)
        ])
    }

    func testCompletionHandleTakesThePastedVariant() throws {
        let service = try makeService(transport: makeTransport())
        let result = processTextAndWait(
            service, config: config(), origin: .shortcut(capture: nil)
        )
        let handle = try XCTUnwrap(result.record)
        let variant = "c"

        handle.setPastedVariant(variant)

        XCTAssertEqual(try singleRecord()["response"] as? [String: String], [
            "fullContent": try XCTUnwrap(result.content),
            "pastedVariant": variant
        ])
    }

    func testSwitchOffHandsOverNoHandleAndWritesNothing() throws {
        let service = try makeService(
            transport: makeTransport(), enabled: false
        )

        let result = processTextAndWait(service, config: config())

        XCTAssertNotNil(result.content)
        XCTAssertNil(result.record)
        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: rootDirectory.path))
    }

    func testUnwritableFolderDoesNotChangeTheRewrite() throws {
        let transport = makeTransport(responses: [
            (200, success), (200, success)
        ])
        let service = try makeService(transport: transport)
        try fileManager.removeItem(at: rootDirectory)
        let obstruction = URL(fileURLWithPath: rootDirectory.path)
        try Data("Occupied".utf8).write(to: obstruction, options: .atomic)
        let baselineService = LLMService(
            environment: [:], session: transport.session
        )
        let configuration = config()

        let baseline = processTextAndWait(
            baselineService, config: configuration
        )
        let result = processTextAndWait(service, config: configuration)

        XCTAssertNotNil(baseline.content)
        XCTAssertEqual(baseline.variantOrError, "b")
        XCTAssertEqual(result.content, baseline.content)
        XCTAssertEqual(result.variantOrError, baseline.variantOrError)
        XCTAssertNotNil(result.record)
        queue.sync {}
        XCTAssertFalse(fileManager.fileExists(atPath: requestsDirectory.path))
    }

    private func config(
        provider: String = AppDefaults.openAiProvider,
        apiKey: String = "test-key",
        screenshot: LLMService.ScreenshotAttachment? = nil,
        accessibilityContext: AccessibilityContext? = nil
    ) -> LLMService.Configuration {
        LLMService.Configuration(
            provider: provider,
            apiKey: apiKey,
            openRouterApiKey: "",
            customProviderApiKey: "",
            customProviderBaseUrl: nil,
            model: "test-model",
            customPrompt: "Rewrite this.",
            context: "Saved context.",
            targetProfileInstruction: nil,
            screenshotAttachment: screenshot,
            accessibilityContext: accessibilityContext,
            reasoningEffort: .medium,
            requestSpeed: .fast
        )
    }

    private func customProviderConfig(
        marker: String,
        customProviderApiKey: String? = nil
    ) -> LLMService.Configuration {
        LLMService.Configuration(
            provider: "custom-endpoint",
            apiKey: "\(marker)-key-1",
            openRouterApiKey: "\(marker)-key-2",
            anthropicApiKey: "\(marker)-key-3",
            customProviderApiKey: customProviderApiKey ?? "\(marker)-key-4",
            customProviderBaseUrl: "https://\(marker).test/v1",
            model: "test-model",
            customPrompt: nil,
            context: nil,
            targetProfileInstruction: nil,
            screenshotAttachment: nil,
            accessibilityContext: nil
        )
    }

    private func makeTransport(
        responses: [(Int, String)]? = nil
    ) -> ScriptedLLMTransport {
        let transport = ScriptedLLMTransport(
            responses: responses ?? [(200, success)]
        )
        addTeardownBlock { transport.invalidate() }
        return transport
    }

    private func makeService(
        transport: ScriptedLLMTransport,
        enabled: Bool = true
    ) throws -> LLMService {
        let settings = DiagnosticsSettings(
            defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)),
            environment: [:],
            isDebugBuild: false,
            rootDirectory: rootDirectory
        )
        try settings.setEnabled(enabled)
        return LLMService(
            environment: [:],
            session: transport.session,
            recorder: RequestRecorder(settings: settings, queue: queue)
        )
    }

    private func requestFiles() throws -> [URL] {
        queue.sync {}
        return try fileManager.contentsOfDirectory(
            at: requestsDirectory, includingPropertiesForKeys: nil
        )
    }

    private func singleRecord() throws -> [String: Any] {
        let files = try requestFiles().filter { $0.pathExtension == "json" }
        XCTAssertEqual(files.count, 1)
        let data = try Data(contentsOf: XCTUnwrap(files.first))
        return try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
    }
}
