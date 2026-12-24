import Foundation

/// OpenAI-compatible Chat Completions for OpenRouter and custom providers.
struct ChatCompletionsFormat: LLMWireFormat {
    let provider: String
    var isReduced: Bool { !excludedParameters.isEmpty }

    /// Parameters a provider rejected earlier; they stay removed on every
    /// later attempt.
    var excludedParameters: Set<LLMCompatibility.Parameter> = []

    private static let appLog = AppLog(category: "ChatCompletionsFormat")

    func makeRequest(
        text: String,
        config: LLMService.Configuration,
        systemInstructions: String
    ) -> URLRequest? {
        guard let url = requestUrl(for: config) else {
            Self.appLog.log(
                "Error: Invalid URL for provider \(config.provider)"
            )
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        configureRequestHeaders(&request, config: config)

        let body = payload(
            text: text,
            config: config,
            systemInstructions: sentInstructions(systemInstructions)
        )

        do {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
            return request
        } catch {
            Self.appLog.log(
                "Error: Failed to encode payload: \(error.localizedDescription)"
            )
            return nil
        }
    }

    func payload(
        text: String,
        config: LLMService.Configuration,
        systemInstructions: String
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "model": config.model,
            "messages": [
                ["role": "system", "content": systemInstructions],
                [
                    "role": "user",
                    "content": userMessageContent(
                        text: text,
                        screenshotAttachment: config.screenshotAttachment
                    )
                ]
            ]
        ]
        if !excludedParameters.contains(.reasoningEffort) {
            payload["reasoning_effort"] = config.reasoningEffort.rawValue
        }
        if !excludedParameters.contains(.responseFormat) {
            payload["response_format"] = [
                "type": "json_schema",
                "json_schema": [
                    "name": "correction_variants",
                    "strict": true,
                    "schema": CorrectionVariantsJSON.jsonSchema
                ]
            ]
        }
        return payload
    }

    /// Always asks for the JSON object: a provider can ignore
    /// `response_format` without an error, and the prompt itself describes the
    /// variants as a list.
    func sentInstructions(_ systemInstructions: String) -> String {
        let names = VariantName.allCases.map(\.rawValue)
            .joined(separator: ", ")
        return systemInstructions + """


<provider_compatibility_output_format>
Return ONLY a valid JSON object with exactly these string keys: \(names).
Do not wrap it in markdown. Do not add commentary.
</provider_compatibility_output_format>
"""
    }

    func variantsContent(
        from data: Data,
        rewriting selectedText: String
    ) -> Result<String, LLMResponseFailure> {
        let object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            Self.appLog.log(
                "Error: JSON parsing error: \(error.localizedDescription)"
            )
            return .failure(.init(message: "JSON parsing error"))
        }

        guard let json = object as? [String: Any] else {
            return .failure(.init(message: "Invalid JSON structure"))
        }
        guard let answer = LLMResponseParser.parse(json) else {
            Self.appLog.log("Error: Could not parse response")
            return .failure(.init(message: "Invalid JSON structure"))
        }
        let reader = LooseVariantsReader(
            selectedText: selectedText,
            isCutOff: LLMResponseParser.isCutOff(json)
        )
        return reader.content(of: answer).mapError {
            Self.appLog.logSize(
                of: Data(answer.utf8), as: "Error: \($0.logName)"
            )
            var failure = $0
            failure.answer = answer
            return failure
        }
    }

    func looseAnswer(in data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data)
                as? [String: Any],
              let answer = LLMResponseParser.parse(json),
              !LooseVariantsReader.isStrict(answer) else { return nil }
        return answer
    }

    func retrying(
        afterErrorData data: Data?,
        statusCode: Int,
        config: LLMService.Configuration
    ) -> LLMWireFormat? {
        let rejected = Set(LLMCompatibility.rejections(
            data: data, statusCode: statusCode,
            checking: isOpenRouter ? [.reasoningEffort] : [.reasoningEffort, .responseFormat]
        ).keys).subtracting(excludedParameters)
        guard !rejected.isEmpty else { return nil }

        // Removed parameters stay removed; at most two retries.
        Self.appLog.log(
            "Retrying without: \(rejected.map(\.rawValue).sorted())"
        )
        var copy = self
        copy.excludedParameters = excludedParameters.union(rejected)
        return copy
    }

    private var isOpenRouter: Bool {
        provider == AppDefaults.openRouterProvider
    }

    private func requestUrl(for config: LLMService.Configuration) -> URL? {
        let rawUrl: String
        if config.provider == AppDefaults.openRouterProvider {
            rawUrl = "https://openrouter.ai/api/v1/chat/completions"
        } else {
            rawUrl = normalizeChatCompletionsUrl(
                config.customProviderBaseUrl ?? ""
            )
        }
        return URL(string: rawUrl)
    }

    private func normalizeChatCompletionsUrl(_ rawUrl: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else { return "" }
        if trimmed.hasSuffix("/chat/completions") {
            return trimmed
        }
        return "\(trimmed)/chat/completions"
    }

    private func configureRequestHeaders(
        _ request: inout URLRequest,
        config: LLMService.Configuration
    ) {
        request.setValue(
            "Bearer \(config.activeApiKey)",
            forHTTPHeaderField: "Authorization"
        )
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if config.provider == AppDefaults.openRouterProvider {
            request.setValue(AppDefaults.appName, forHTTPHeaderField: "X-Title")
        }
    }

    private func userMessageContent(
        text: String,
        screenshotAttachment: LLMService.ScreenshotAttachment?
    ) -> Any {
        guard let screenshotAttachment = screenshotAttachment else {
            return text
        }

        return [
            ["type": "text", "text": text],
            [
                "type": "image_url",
                "image_url": [
                    "url": screenshotAttachment.dataURL,
                    "detail": LLMService.ScreenshotAttachment.detail
                ]
            ]
        ]
    }
}
