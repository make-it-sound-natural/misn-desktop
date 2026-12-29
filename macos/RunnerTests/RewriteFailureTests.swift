import XCTest
@testable import Make_It_Sound_Natural

/// Which reason the window hears for a failure.
final class RewriteFailureTests: XCTestCase {
    private func reason(
        _ code: URLError.Code,
        hasFixedAddress: Bool = true
    ) -> RewriteFailureReason {
        RewriteFailureReason(
            networkError: URLError(code), hasFixedAddress: hasFixedAddress
        )
    }

    private func reason(
        status: Int,
        body: String = "{}"
    ) -> RewriteFailureReason {
        LLMErrorMessageParser.errorInfo(
            from: Data(body.utf8), statusCode: status
        ).reason
    }

    func testWithoutAConnection() {
        let codes: [URLError.Code] = [
            .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff
        ]
        for hasFixedAddress in [true, false] {
            for code in codes {
                XCTAssertEqual(
                    reason(code, hasFixedAddress: hasFixedAddress),
                    .offline,
                    "hasFixedAddress: \(hasFixedAddress), code: \(code.rawValue)"
                )
            }
        }
        for code in [URLError.Code.cannotFindHost, .dnsLookupFailed] {
            XCTAssertEqual(reason(code), .offline, "code: \(code.rawValue)")
        }
    }

    /// The name in an address that the user has typed may have a mistake.
    func testAnAddressThatTheUserHasTypedMayBeWrong() {
        for code in [URLError.Code.cannotFindHost, .dnsLookupFailed] {
            XCTAssertEqual(
                reason(code, hasFixedAddress: false),
                .network,
                "code: \(code.rawValue)"
            )
        }
    }

    func testOtherTroubleOfTheNetwork() {
        let codes: [URLError.Code] = [
            .timedOut,
            .secureConnectionFailed,
            .cannotConnectToHost,
            .networkConnectionLost
        ]
        let proxy = NSError(
            domain: kCFErrorDomainCFNetwork as String, code: 310
        )
        for hasFixedAddress in [true, false] {
            for code in codes {
                XCTAssertEqual(
                    reason(code, hasFixedAddress: hasFixedAddress),
                    .network,
                    "hasFixedAddress: \(hasFixedAddress), code: \(code.rawValue)"
                )
            }
            XCTAssertEqual(
                RewriteFailureReason(
                    networkError: proxy, hasFixedAddress: hasFixedAddress
                ),
                .network,
                "hasFixedAddress: \(hasFixedAddress)"
            )
        }
        let file = NSError(
            domain: NSCocoaErrorDomain, code: NSURLErrorNotConnectedToInternet
        )
        XCTAssertEqual(
            RewriteFailureReason(networkError: file, hasFixedAddress: true),
            .other
        )
    }

    func testAnswersOfTheProvider() {
        XCTAssertEqual(reason(status: 401), .auth)
        XCTAssertEqual(reason(status: 403), .auth)
        XCTAssertEqual(reason(status: 402), .limit)
        XCTAssertEqual(reason(status: 429), .limit)
        XCTAssertEqual(reason(status: 500), .other)
        XCTAssertEqual(
            reason(status: 400, body: #"{"error":{"code":"invalid_api_key"}}"#),
            .auth
        )
        XCTAssertEqual(
            reason(status: 400, body: #"{"error":{"code":"insufficient_quota"}}"#),
            .limit
        )
    }

    func testWhatGoesToDart() {
        XCTAssertEqual(
            RewriteFailure(reason: .auth, message: "No", provider: "openai")
                .arguments,
            ["reason": "auth", "message": "No", "provider": "openai"]
        )
        XCTAssertNil(RewriteFailure.noAccess.arguments["provider"])
        XCTAssertEqual(
            RewriteFailure(reason: .network, message: "No").arguments,
            ["reason": "network", "message": "No"]
        )
    }

    /// Dart has words for it in the language of the app.
    func testAFailureWithoutAReasonHasNoEnglishWords() {
        XCTAssertEqual(
            RewriteFailure.unknown.arguments,
            ["reason": "other", "message": ""]
        )
    }

    // MARK: - What the service reports

    private func failure(
        of configuration: LLMService.Configuration,
        session: URLSession
    ) -> RewriteFailure? {
        let task = RewriteTask()
        let service = LLMService(session: session)
        let isOver = expectation(description: "the rewrite is over")
        service.processText(
            "text", config: configuration, origin: .rewrite, task: task
        ) { _, _, _ in isOver.fulfill() }
        withExtendedLifetime(service) { wait(for: [isOver], timeout: 3) }
        return task.failure
    }

    private func configuration(
        provider: String = AppDefaults.openAiProvider,
        key: String = "test-key"
    ) -> LLMService.Configuration {
        LLMService.Configuration(
            provider: provider,
            apiKey: key,
            openRouterApiKey: "",
            customProviderApiKey: key,
            customProviderBaseUrl: "https://example.test/v1",
            model: "test-model",
            customPrompt: nil,
            context: nil,
            targetProfileInstruction: nil
        )
    }

    func testTheTaskKnowsWhyItFailed() {
        let transport = ScriptedLLMTransport(responses: [
            (401, #"{"error":{"message":"Wrong key"}}"#)
        ])
        defer { transport.invalidate() }

        let refused = failure(of: configuration(), session: transport.session)
        let missing = failure(
            of: configuration(key: ""), session: transport.session
        )

        XCTAssertEqual(refused?.reason, .auth)
        XCTAssertEqual(refused?.provider, AppDefaults.openAiProvider)
        XCTAssertEqual(missing?.reason, .setup)
    }

    /// Dart keeps the message about a refused key in the preferences.
    func testAKeyInTheAnswerOfTheProviderIsNotShown() {
        let keys = ["first-secret", "first-secret-and-more", "third-secret", "own-secret"]
        let lead = String(
            repeating: "a", count: LLMErrorMessageParser.maxUserErrorLength - 6
        ) + " "
        let transport = ScriptedLLMTransport(responses: keys.flatMap { key in
            ["No \(key) here", lead + key].map {
                (401, #"{"error":{"message":"\#($0)"}}"#)
            }
        })
        defer { transport.invalidate() }
        let configuration = LLMService.Configuration(
            provider: "own",
            apiKey: keys[0],
            openRouterApiKey: keys[1],
            anthropicApiKey: keys[2],
            customProviderApiKey: keys[3],
            customProviderBaseUrl: "https://example.test/v1",
            model: "test-model",
            customPrompt: nil,
            context: nil,
            targetProfileInstruction: nil
        )

        for key in keys {
            let whole = failure(of: configuration, session: transport.session)
            XCTAssertEqual(whole?.message, "No [redacted] here", key)

            // Here the display cuts the key in half.
            let halved = failure(of: configuration, session: transport.session)
            XCTAssertEqual(halved?.message, lead + "[red…", key)
        }
    }

    func testTheMessageKeepsTheWordsOfMacOSWithoutAPrefix() {
        let settings = URLSessionConfiguration.ephemeral
        settings.protocolClasses = [UnknownHostURLProtocol.self]
        let session = URLSession(configuration: settings)
        defer { session.invalidateAndCancel() }

        let ours = failure(of: configuration(), session: session)
        let own = failure(
            of: configuration(provider: "local"), session: session
        )

        XCTAssertEqual(ours?.reason, .offline)
        XCTAssertEqual(own?.reason, .network)
        XCTAssertEqual(
            own?.message, URLError(.cannotFindHost).localizedDescription
        )
    }
}

/// No address is found.
private final class UnknownHostURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(
        for request: URLRequest
    ) -> URLRequest {
        request
    }

    override func startLoading() {
        client?.urlProtocol(
            self, didFailWithError: URLError(.cannotFindHost)
        )
    }

    override func stopLoading() {}
}
