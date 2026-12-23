import Foundation

/// Service for communicating with LLM APIs (OpenAI, OpenRouter, etc.)
class LLMService {
    struct ScreenshotAttachment {
        /// Low detail shrinks the image to 512 px, and the text in a window
        /// becomes unreadable.
        static let detail = "high"

        let mimeType: String
        let base64Data: String

        var dataURL: String {
            "data:\(mimeType);base64,\(base64Data)"
        }
    }

    struct Configuration {
        let provider: String
        let apiKey: String
        let openRouterApiKey: String
        var anthropicApiKey: String = AppDefaults.apiKey
        let customProviderApiKey: String
        let customProviderBaseUrl: String?
        let model: String
        let customPrompt: String?
        let context: String?
        let targetProfileInstruction: String?
        var screenshotAttachment: ScreenshotAttachment?
        var accessibilityContext: AccessibilityContext?
        var reasoningEffort: ReasoningEffort = AppDefaults.reasoningEffort
        var requestSpeed: RequestSpeed = AppDefaults.requestSpeed
        /// Why the Accessibility read could not serve as context. Only
        /// reported in debug logs; it never reaches the prompt.
        var accessibilityFallbackReason: AccessibilityContext.UnusableReason?

        /// Shared by the shortcut before capture and the service before sending.
        var setupError: String? {
            if provider.isEmpty {
                return "Choose a provider and model in Settings."
            }
            if model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Add a model for the selected provider in Settings."
            }
            if activeApiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return "Add an API key for the selected provider in Settings."
            }
            return nil
        }

        /// The key for `provider`: built-in providers have their own keys,
        /// every other provider uses the custom provider key.
        var activeApiKey: String {
            if provider == AppDefaults.openRouterProvider {
                return openRouterApiKey
            }
            if provider == AppDefaults.openAiProvider {
                return apiKey
            }
            if provider == AppDefaults.anthropicProvider {
                return anthropicApiKey
            }
            return customProviderApiKey
        }
    }

    private let appLog = AppLog(category: "LLMService")
    let environment: [String: String]

    private let session: URLSession
    private let recorder: RequestRecorder?
    private let reducedFormats = LLMReducedFormatCache()

    weak var delegate: LLMServiceDelegate?

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        session: URLSession = .shared,
        recorder: RequestRecorder? = nil
    ) {
        self.environment = environment
        self.session = session
        self.recorder = recorder
    }

    /// The completion's third argument is this request's record, nil
    /// when requests are not recorded.
    /// - Parameter task: Cancels the rewrite. Then neither the delegate nor
    ///   the completion hears of it. After a failure it knows the reason.
    func processText(
        _ text: String,
        config: Configuration,
        origin: RequestOrigin,
        task: RewriteTask = RewriteTask(),
        completion: @escaping (String?, String?, RequestRecordHandle?) -> Void
    ) {
        logRequestSettings(config)

        let finalInstructions = buildFinalSystemInstructions(
            text: text, config: config
        )
        let record = recorder?.begin(RecordedRequest(
            origin: origin,
            provider: config.provider,
            model: config.model,
            reasoningEffort: config.reasoningEffort,
            requestSpeed: config.requestSpeed,
            systemPrompt: finalInstructions,
            userText: text,
            screenshot: config.screenshotAttachment
        ))
        let rewrite = RewriteRequest(
            text: text, config: config, systemInstructions: finalInstructions,
            record: record, task: task
        )
        let complete: (String?, String?) -> Void = { content, variantOrError in
            guard task.finish() else { return }
            completion(content, variantOrError, record)
        }

        if let configurationError = config.setupError {
            reportFailure(configurationError, reason: .setup, for: rewrite)
            complete(nil, configurationError)
            return
        }

        appLog.debugOnly("═══════════════ LLM REQUEST ═══════════════")
        appLog.debugOnly("Original message length: \(text.count)")
        appLog.debugOnly("───────────────────────────────────────────")
        appLog.debugOnly("Model: \(config.model)")
        appLog.debugOnly("Provider: \(config.provider)")
        appLog.debugOnly("───────────────────────────────────────────")
        appLog.debugOnly(
            debugRequestContextLines(config: config).joined(separator: "\n")
        )
        appLog.debugOnly("═══════════════════════════════════════════")

        appLog.debugOnly("System prompt length: \(finalInstructions.count)")
        appLog.debugOnly("═══════════════════════════════════════════")

        executeRequest(
            rewrite,
            format: startingFormat(for: config),
            completion: complete
        )
    }

    private func logRequestSettings(_ config: Configuration) {
        appLog.log("Using provider: \(config.provider), model: \(config.model)")
        appLog.log(
            "Request settings: speed=\(config.requestSpeed.rawValue), " +
            "reasoning=\(config.reasoningEffort.rawValue)"
        )
        appLog.log(
            "Target profile instruction: " +
            targetProfileLogValue(config.targetProfileInstruction)
        )
    }

    /// The format these settings were reduced to after an earlier
    /// rejection, or the provider's full format.
    private func startingFormat(for config: Configuration) -> LLMWireFormat {
        if let cached = reducedFormats.format(for: .init(config: config)) {
            appLog.log("Wire format: \(type(of: cached)), using previous fallback")
            return cached
        }
        let format = LLMWireFormatFactory.forProvider(config.provider)
        appLog.log("Wire format: \(type(of: format))")
        return format
    }

    /// The editable prompt and fixed rules, then the manual `Context:`, the
    /// `<app_context>` section and the screenshot note, in that order.
    func buildFinalSystemInstructions(
        text: String,
        config: Configuration
    ) -> String {
        let systemInstructions = buildSystemPrompt(
            customPrompt: config.customPrompt,
            targetProfileInstruction: config.targetProfileInstruction
        )
        let withContext = appendContextIfNeeded(
            systemInstructions: systemInstructions,
            userText: text,
            context: config.context ?? "",
            model: config.model
        )
        let withAppContext = appendAppContextIfNeeded(
            systemInstructions: withContext,
            context: config.accessibilityContext
        )
        return appendScreenshotInstructionIfNeeded(
            systemInstructions: withAppContext,
            hasScreenshot: config.screenshotAttachment != nil
        )
    }

    func buildSystemPrompt(
        customPrompt: String?,
        targetProfileInstruction: String?
    ) -> String {
        let editablePrompt: String
        if let custom = customPrompt, !custom.isEmpty {
            appLog.log("Using custom prompt (length: \(custom.count))")
            editablePrompt = custom
        } else {
            appLog.log("Using default prompt")
            editablePrompt = PromptTemplates.defaultCustomizablePrompt
        }

        return editablePrompt
            + PromptTemplates.targetProfileSection(
                instruction: targetProfileInstruction
            )
            + PromptTemplates.fixedPromptSection
    }

    private func targetProfileLogValue(_ instruction: String?) -> String {
        guard let instruction = instruction?.trimmingCharacters(
            in: .whitespacesAndNewlines
        ), !instruction.isEmpty else {
            return "(none; PromptTemplates fallback will use American English)"
        }

        return "configured (length: \(instruction.count))"
    }

    private func appendContextIfNeeded(
        systemInstructions: String,
        userText: String,
        context: String,
        model: String
    ) -> String {
        guard !context.isEmpty else { return systemInstructions }

        let truncatedContext = TokenCounter.truncateContextIfNeeded(
            systemInstructions: systemInstructions,
            userText: userText,
            context: context,
            model: model,
            logger: appLog.log
        )

        guard !truncatedContext.isEmpty else { return systemInstructions }

        return systemInstructions + "\n\nContext:\n\(truncatedContext)"
    }
}

extension LLMService {
    func appendScreenshotInstructionIfNeededForTesting(
        systemInstructions: String,
        hasScreenshot: Bool
    ) -> String {
        appendScreenshotInstructionIfNeeded(
            systemInstructions: systemInstructions,
            hasScreenshot: hasScreenshot
        )
    }

    private func appendAppContextIfNeeded(
        systemInstructions: String,
        context: AccessibilityContext?
    ) -> String {
        guard let context = context,
              let section = PromptTemplates.appContextSection(context) else {
            return systemInstructions
        }
        return systemInstructions + "\n\n" + section
    }

    private func appendScreenshotInstructionIfNeeded(
        systemInstructions: String,
        hasScreenshot: Bool
    ) -> String {
        guard hasScreenshot else { return systemInstructions }
        return systemInstructions + """


Screenshot context:
The screenshot is context only: the app window, or the part of it around the
field the user is typing in. Use it to see who wrote what and what the
conversation, document, or product state is. Rewrite only the selected text.
Do not describe the screenshot. Do not add new facts from the screenshot unless
they are needed to preserve the selected text's intended meaning. When
app_context is also present, it is the exact text; if the two disagree, trust
app_context.
"""
    }

    /// What every attempt of one rewrite sends, whatever the format.
    private struct RewriteRequest {
        let text: String
        let config: Configuration
        let systemInstructions: String
        let record: RequestRecordHandle?
        let task: RewriteTask
    }

    private func executeRequest(
        _ rewrite: RewriteRequest,
        format: LLMWireFormat,
        completion: @escaping (String?, String?) -> Void
    ) {
        rewrite.record?.setSystemPrompt(
            format.sentInstructions(rewrite.systemInstructions)
        )
        guard let request = format.makeRequest(
            text: rewrite.text,
            config: rewrite.config,
            systemInstructions: rewrite.systemInstructions
        ) else {
            let message = "Failed to encode payload"
            reportFailure(message, for: rewrite)
            completion(nil, message)
            return
        }
        let startTime = Date()

        let task = session.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }
            guard rewrite.task.isRunning else {
                self.appLog.log("Rewrite cancelled")
                rewrite.record?.finish(content: nil, error: "Cancelled")
                return
            }

            let elapsed = Date().timeIntervalSince(startTime)
            self.appLog.log(
                "Network request finished in " +
                "\(String(format: "%.3f", elapsed))s"
            )

            if let error = error {
                self.handleNetworkError(
                    error,
                    rewrite: rewrite,
                    completion: completion
                )
                return
            }

            guard let httpResponse = response as? HTTPURLResponse else {
                self.appLog.log("Error: Invalid response type")
                let message = "Invalid response"
                self.reportFailure(message, for: rewrite)
                completion(nil, message)
                return
            }

            self.appLog.log("HTTP Status Code: \(httpResponse.statusCode)")

            guard httpResponse.statusCode == 200 else {
                self.retryOrReportError(
                    statusCode: httpResponse.statusCode,
                    data: data,
                    rewrite: rewrite,
                    format: format,
                    completion: completion
                )
                return
            }

            guard let data = data else {
                self.appLog.log("Error: No data received")
                let message = "No response data from AI service."
                self.reportFailure(message, for: rewrite)
                completion(nil, message)
                return
            }

            self.handleSuccessResponse(
                data: data,
                format: format,
                elapsedNetwork: elapsed,
                rewrite: rewrite,
                completion: completion
            )
        }
        rewrite.task.send(task)
    }

    /// Sends `rewrite` again without the parameters the provider rejected,
    /// or reports the error when there is nothing to drop.
    private func retryOrReportError(
        statusCode: Int,
        data: Data?,
        rewrite: RewriteRequest,
        format: LLMWireFormat,
        completion: @escaping (String?, String?) -> Void
    ) {
        let errorInfo = parseErrorInfo(from: data, statusCode: statusCode)
        if !errorInfo.isAuthenticationFailure,
           let retryFormat = format.retrying(
               afterErrorData: data,
               statusCode: statusCode,
               config: rewrite.config
           ) {
            appLog.log("Retrying with compatible request options")
            executeRequest(
                rewrite,
                format: retryFormat,
                completion: completion
            )
            return
        }

        reportErrorResponse(
            errorInfo,
            rewrite: rewrite,
            completion: completion
        )
    }

    private func handleNetworkError(
        _ error: Error,
        rewrite: RewriteRequest,
        completion: @escaping (String?, String?) -> Void
    ) {
        let message = "Network error: \(error.localizedDescription)"
        let networkError = error as NSError
        appLog.log(
            "Error: network request failed " +
            "(\(networkError.domain) \(networkError.code))"
        )
        appLog.debugOnly("Error: \(message)")
        let provider = rewrite.config.provider
        reportFailure(
            message,
            shownAs: error.localizedDescription,
            reason: RewriteFailureReason(
                networkError: error,
                hasFixedAddress: AppDefaults.builtInProviders.contains(provider)
            ),
            for: rewrite
        )
        completion(nil, message)
    }

    private func reportErrorResponse(
        _ errorInfo: LLMErrorMessageParser.ErrorInfo,
        rewrite: RewriteRequest,
        completion: @escaping (String?, String?) -> Void
    ) {
        reportFailure(
            errorInfo.message,
            recordedAs: errorInfo.fullMessage,
            reason: errorInfo.reason,
            for: rewrite
        )
        completion(nil, errorInfo.message)
    }

    /// Records the delegate's error even when the completion carries no error.
    ///
    /// `fullMessage` is the text before it was cut for display: the record
    /// keeps all of it, and a key cut in half could not be redacted.
    /// `shownMessage` is what the window writes behind the word "Error".
    private func reportFailure(
        _ message: String,
        recordedAs fullMessage: String? = nil,
        shownAs shownMessage: String? = nil,
        reason: RewriteFailureReason = .other,
        for rewrite: RewriteRequest
    ) {
        rewrite.task.failure = RewriteFailure(
            reason: reason,
            message: shownMessage ?? message,
            provider: rewrite.config.provider
        )
        rewrite.record?.finish(
            content: nil,
            error: redactedRecordError(
                fullMessage ?? message, config: rewrite.config
            )
        )
        delegate?.llmService(
            self,
            didFailWithError: message,
            isAuthenticationFailure: reason == .auth,
            provider: rewrite.config.provider
        )
    }

    /// A shorter key is a placeholder for a local provider, not a secret;
    /// replacing it would garble ordinary words and digits in the error text.
    private static let shortestRedactedKeyLength = 8

    /// Errors from the provider or system can repeat a key or endpoint host.
    private func redactedRecordError(
        _ message: String,
        config: Configuration
    ) -> String {
        let keys = [
            config.apiKey,
            config.openRouterApiKey,
            config.anthropicApiKey,
            config.customProviderApiKey
        ].filter { $0.count >= Self.shortestRedactedKeyLength }

        var redacted = message
        for key in keys {
            redacted = redacted.replacingOccurrences(
                of: key, with: "[redacted]", options: .literal
            )
        }
        // A host means the same in any letter case, and an error can
        // repeat it in a case the user did not type.
        if let baseURL = config.customProviderBaseUrl,
           let host = URL(string: baseURL)?.host, !host.isEmpty {
            redacted = redacted.replacingOccurrences(
                of: host, with: "[redacted]", options: .caseInsensitive
            )
        }
        return redacted
    }

    private func parseErrorInfo(
        from data: Data?,
        statusCode: Int
    ) -> LLMErrorMessageParser.ErrorInfo {
        guard let data = data, !data.isEmpty else {
            appLog.log("Error: HTTP Error: \(statusCode)")
            return LLMErrorMessageParser.errorInfo(from: nil, statusCode: statusCode)
        }

        appLog.log("Error: API error body: \(data.count) bytes")
        if let errorBody = String(data: data, encoding: .utf8) {
            appLog.debugOnly("Error: API Error Body: \(errorBody)")
        }

        return LLMErrorMessageParser.errorInfo(from: data, statusCode: statusCode)
    }

    private func handleSuccessResponse(
        data: Data,
        format: LLMWireFormat,
        elapsedNetwork: TimeInterval,
        rewrite: RewriteRequest,
        completion: @escaping (String?, String?) -> Void
    ) {
        let content: String
        switch format.variantsContent(from: data) {
        case .success(let variantsContent):
            content = variantsContent
        case .failure(let failure):
            appLog.log(
                "Error: response not usable " +
                "(message length: \(failure.message.count))"
            )
            appLog.debugOnly("Error: \(failure.message)")
            reportFailure(failure.message, for: rewrite)
            completion(nil, failure.message)
            return
        }

        appLog.log("Successfully parsed content. Length: \(content.count)")

        if format.isReduced {
            reducedFormats.store(format, for: .init(config: rewrite.config))
        }
        delegate?.llmService(
            self, didReceiveTimingData: (rewrite.config.model, elapsedNetwork)
        )

        let fullContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
        let bestVariant = extractVariant(from: fullContent)

        appLog.debugOnly("═══════════════ LLM RESPONSE ══════════════")
        appLog.debugOnly("Full content:\n\(fullContent)")
        appLog.debugOnly("───────────────────────────────────────────")
        appLog.debugOnly("Selected variant:\n\(bestVariant)")
        appLog.debugOnly("═══════════════════════════════════════════")

        rewrite.record?.finish(content: fullContent, error: nil)
        completion(fullContent, bestVariant)
    }
}
protocol LLMServiceDelegate: AnyObject {
    func llmService(
        _ service: LLMService,
        didFailWithError error: String,
        isAuthenticationFailure: Bool,
        provider: String
    )
    func llmService(_ service: LLMService, didReceiveTimingData: (String, TimeInterval))
}

extension LLMService {
    func extractVariant(
        from content: String,
        variant: String = AppDefaults.variant
    ) -> String {
        appLog.log("Extracting variant: \(variant)")
        let markers = [
            "Balanced": ("---BALANCED---", "---CASUAL---"),
            "Casual": ("---CASUAL---", "---FORMAL---"),
            "Formal": ("---FORMAL---", "---CONCISE---"),
            "Concise": ("---CONCISE---", nil)
        ]
        guard let (startMarker, endMarker) = markers[variant] else {
            return extractVariant(from: content, variant: "Balanced")
        }
        guard let range = content.range(of: startMarker) else { return content }
        let startIndex = range.upperBound
        if let endMarker = endMarker,
           let endRange = content.range(of: endMarker, range: startIndex..<content.endIndex) {
            let extracted = String(content[startIndex..<endRange.lowerBound])
            return extracted.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            return String(content[startIndex...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// The variant to paste, or nil when the model left it blank: structured
    /// output guarantees the keys, not that their values hold any text.
    func pasteableVariant(from content: String, variant: String) -> String? {
        let extracted = extractVariant(from: content, variant: variant)
        return extracted.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty ? nil : extracted
    }
}
