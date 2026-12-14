import XCTest
@testable import Make_It_Sound_Natural

final class LLMServiceOpenAIResponsesTests: XCTestCase {
    private let success = #"""
    {
      "status": "completed",
      "incomplete_details": null,
      "output": [
        {"type": "reasoning", "content": null, "summary": []},
        {"type": "message", "content": [{
          "type": "output_text", "annotations": [],
          "text": "{\"balanced\":\"b\",\"casual\":\"c\",\"formal\":\"f\",\"concise\":\"n\"}"
        }]}
      ]
    }
    """#

    func testRewriteSendsOneResponsesRequestAndReturnsVariants() {
        let outcome = run(responses: [(200, success)])

        XCTAssertEqual(outcome.requests.count, 1)
        XCTAssertEqual(
            outcome.requests.first?.url?.absoluteString,
            "https://api.openai.com/v1/responses"
        )
        XCTAssertEqual(
            outcome.content,
            "---BALANCED---\nb\n\n---CASUAL---\nc\n\n" +
            "---FORMAL---\nf\n\n---CONCISE---\nn"
        )
        XCTAssertEqual(outcome.variantOrError, "b")
        XCTAssertNil(outcome.delegate.error)
    }

    func testFasterTierRateLimitShowsProviderMessageWithoutRetry() throws {
        let message = "Ultrafast rate limit reached."
        let body = #"{"error":{"message":"Ultrafast rate limit reached."}}"#
        let outcome = run(responses: [(429, body)], speed: .ultrafast)

        XCTAssertEqual(outcome.requests.count, 1)
        let data = try XCTUnwrap(outcome.requests.first?.httpBody)
        let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(payload["service_tier"] as? String, "ultrafast")
        XCTAssertNil(outcome.content)
        XCTAssertEqual(outcome.variantOrError, message)
        XCTAssertEqual(outcome.delegate.error, message)
        XCTAssertEqual(outcome.delegate.provider, AppDefaults.openAiProvider)
        XCTAssertFalse(outcome.delegate.isAuthenticationFailure)
    }

    func testReasoningRejectionRetriesWithoutReasoningAndReturnsVariants() throws {
        let rejections = [
            ("gpt-4.1", "reasoning", "unsupported_parameter"),
            ("gpt-4o-mini", "reasoning", "unsupported_parameter"),
            ("custom-reasoning-model", "reasoning.effort", "unsupported_parameter")
        ]
        for status in [400, 422] {
            for (model, parameter, code) in rejections {
                let error = """
                {"error":{"param":"\(parameter)","code":"\(code)",
                "message":"Unsupported parameter or value: \(parameter)"}}
                """
                let outcome = run(
                    responses: [(status, error), (200, success)],
                    speed: .ultrafast, model: model
                )
                XCTAssertEqual(outcome.requests.count, 2)
                guard outcome.requests.count == 2 else { continue }
                let first = try jsonBody(outcome.requests[0])
                let second = try jsonBody(outcome.requests[1])
                XCTAssertEqual(
                    first["reasoning"] as? [String: String], ["effort": "none"]
                )
                var expected = first
                expected.removeValue(forKey: "reasoning")
                XCTAssertEqual(second as NSDictionary, expected as NSDictionary)
                XCTAssertEqual(second["service_tier"] as? String, "ultrafast")
                XCTAssertNotNil(outcome.content)
                XCTAssertEqual(outcome.variantOrError, "b")
                XCTAssertNil(outcome.delegate.error)
            }
        }
    }

    func testRejectedReasoningStaysOffForTheSameModelAndEffort() throws {
        let error = #"{"error":{"param":"reasoning","code":"unsupported_parameter"}}"#
        let transport = ScriptedLLMTransport(responses: [
            (400, error), (200, success), (200, success),
            (200, success), (200, success)
        ])
        defer { transport.invalidate() }
        let service = LLMService(session: transport.session)

        for (model, effort) in [
            ("gpt-4.1", ReasoningEffort.none), ("gpt-4.1", .none),
            ("gpt-6.1-sol", .none), ("gpt-4.1", .low)
        ] {
            let result = processTextAndWait(
                service, config: config(model: model, effort: effort)
            )
            XCTAssertEqual(result.variantOrError, "b")
        }

        XCTAssertEqual(transport.requests.count, 5)
        guard transport.requests.count == 5 else { return }
        let reasoning = try transport.requests.map {
            try jsonBody($0)["reasoning"] as? [String: String]
        }
        XCTAssertEqual(reasoning, [
            ["effort": "none"], nil, nil, ["effort": "none"], ["effort": "low"]
        ])
    }

    private let tierError = #"{"error":{"param":"service_tier","code":"unsupported_value"}}"#
    private let effortError = #"{"error":{"param":"reasoning.effort","code":"unsupported_value"}}"#

    func testRejectedValuesStepDownInEitherOrderAndPreserveOtherFields() throws {
        for speedFirst in [true, false] {
            let errors = speedFirst ? [tierError, effortError] : [effortError, tierError]
            let outcome = run(
                responses: [(400, errors[0]), (422, errors[1]), (200, success)],
                speed: .ultrafast, model: "future-model"
            )
            XCTAssertEqual(outcome.variantOrError, "b")
            XCTAssertEqual(outcome.requests.count, 3)
            guard outcome.requests.count == 3 else { continue }
            var expected = try jsonBody(outcome.requests[0])
            XCTAssertEqual(expected["service_tier"] as? String, "ultrafast")
            XCTAssertEqual(expected["reasoning"] as? [String: String], ["effort": "none"])
            for (index, error) in errors.enumerated() {
                if error == tierError {
                    expected["service_tier"] = "fast"
                } else {
                    expected["reasoning"] = ["effort": "low"]
                }
                let payload = try jsonBody(outcome.requests[index + 1])
                XCTAssertEqual(payload as NSDictionary, expected as NSDictionary)
            }
        }
    }

    func testRetriesStopWhenBothOptionsHaveBeenRemoved() throws {
        let message = "Unsupported value for service_tier"
        let error = #"{"error":{"message":"Unsupported value for service_tier"}}"#
        let outcome = run(
            responses: [(400, tierError), (422, effortError), (400, tierError),
                        (400, effortError), (422, error)], speed: .ultrafast
        )
        let bodies = try outcome.requests.map(jsonBody)
        XCTAssertEqual(bodies.map { $0["service_tier"] as? String }, [
            "ultrafast", "fast", "fast", nil, nil
        ])
        XCTAssertEqual(bodies.map { ($0["reasoning"] as? [String: String])?["effort"] }, [
            "none", "none", "low", "low", nil
        ])
        XCTAssertNil(outcome.content)
        XCTAssertEqual(outcome.delegate.error, message)
    }

    func testUnsupportedTierParameterSkipsFastAndKeepsReasoning() throws {
        let error = #"{"error":{"param":"service_tier","code":"unsupported_parameter"}}"#
        let outcome = run(responses: [(400, error), (200, success)], speed: .ultrafast)
        XCTAssertEqual(outcome.requests.count, 2)
        let payload = try jsonBody(XCTUnwrap(outcome.requests.last))
        XCTAssertNil(payload["service_tier"])
        XCTAssertEqual(payload["reasoning"] as? [String: String], ["effort": "none"])
        XCTAssertEqual(outcome.variantOrError, "b")
    }

    func testOnlySuccessfulFallbackIsReusedForMatchingSettings() throws {
        let transport = ScriptedLLMTransport(responses: [
            (400, tierError), (200, "{}"),
            (400, tierError), (200, success),
            (200, success), (200, success), (200, success), (200, success)
        ])
        defer { transport.invalidate() }
        let service = LLMService(session: transport.session)
        let original = config(speed: .fast)
        for settings in [
            original, original, original, config(speed: .ultrafast),
            config(speed: .fast, model: "other"), config(speed: .fast, effort: .medium)
        ] {
            _ = processTextAndWait(service, config: settings)
        }
        let tiers = try transport.requests.map { try jsonBody($0)["service_tier"] as? String }
        XCTAssertEqual(tiers, ["fast", nil, "fast", nil, nil, "ultrafast", "fast", "fast"])
    }

    func testMessageOnlyValueRejectionsLowerBothOptions() throws {
        let error = """
        {"error":{"message":"Unsupported value for service_tier. Invalid value for reasoning.effort."}}
        """
        let outcome = run(responses: [(422, error), (200, success)], speed: .ultrafast)
        XCTAssertEqual(outcome.variantOrError, "b")
        let retry = try jsonBody(XCTUnwrap(outcome.requests.last))
        XCTAssertEqual(retry["service_tier"] as? String, "fast")
        XCTAssertEqual(retry["reasoning"] as? [String: String], ["effort": "low"])
    }

    func testMixedRejectionsOnlyDropTheUnsupportedField() throws {
        let error = """
        {"error":{"message":"Unsupported parameter: reasoning. Invalid value for service_tier."}}
        """
        let outcome = run(responses: [(400, error), (200, success)], speed: .ultrafast)
        XCTAssertEqual(outcome.variantOrError, "b")
        let retry = try jsonBody(XCTUnwrap(outcome.requests.last))
        XCTAssertEqual(retry["service_tier"] as? String, "fast")
        XCTAssertNil(retry["reasoning"])
    }

    func testUnrelatedTierFailuresNeverDowngrade() {
        let errors = [
            (400, #"{"error":{"param":"service_tier","message":"Quota exceeded"}}"#),
            (400, #"{"error":{"message":"Unsupported parameter: service_tier.extra"}}"#),
            (400, #"{"error":{"param":"model","message":"Unsupported value for service_tier"}}"#),
            (400, #"{"error":{"message":"service_tier temporarily unavailable"}}"#),
            (400, #"{"error":{"message":"Unsupported parameter: speed"}}"#),
            (400, #"{"error":{"code":"insufficient_quota","message":"Fast service_tier is not supported"}}"#),
            (401, tierError), (403, tierError), (429, tierError), (500, tierError)
        ]
        for error in errors {
            let outcome = run(responses: [error], speed: .ultrafast)
            XCTAssertEqual(outcome.requests.count, 1)
            XCTAssertNil(outcome.content)
        }
    }

    private struct Outcome {
        let requests: [URLRequest]
        let content: String?
        let variantOrError: String?
        let delegate: CapturingLLMDelegate
    }

    private func run(
        responses: [(Int, String)],
        speed: RequestSpeed = .standard,
        model: String = "gpt-6.1-sol"
    ) -> Outcome {
        let transport = ScriptedLLMTransport(responses: responses)
        defer { transport.invalidate() }
        let service = LLMService(session: transport.session)
        let delegate = CapturingLLMDelegate()
        service.delegate = delegate
        let result = processTextAndWait(
            service, config: config(speed: speed, model: model)
        )
        return Outcome(
            requests: transport.requests, content: result.content,
            variantOrError: result.variantOrError, delegate: delegate
        )
    }

    private func config(
        speed: RequestSpeed = .standard,
        model: String = "gpt-6.1-sol",
        effort: ReasoningEffort = .none
    ) -> LLMService.Configuration {
        .init(
            provider: AppDefaults.openAiProvider,
            apiKey: "openai-key", openRouterApiKey: "", customProviderApiKey: "",
            customProviderBaseUrl: nil, model: model, customPrompt: nil,
            context: nil, targetProfileInstruction: nil, screenshotAttachment: nil,
            accessibilityContext: nil, reasoningEffort: effort,
            requestSpeed: speed
        )
    }
}
