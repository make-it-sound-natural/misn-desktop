import FlutterMacOS

// Model preferences are synchronized from persisted Flutter settings.
extension MethodChannelHandler {
    func handleSetReasoningEffort(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let value = call.arguments as? String,
              let effort = ReasoningEffort(rawValue: value) else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Unknown reasoning effort",
                details: nil
            ))
            return
        }
        reasoningEffort = effort
        result(nil)
    }

    func handleSetRequestSpeed(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let value = call.arguments as? String,
              let speed = RequestSpeed(rawValue: value) else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Unknown request speed",
                details: nil
            ))
            return
        }
        requestSpeed = speed
        result(nil)
    }

    func handleSetModel(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let mdl = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Model must be a string", details: nil))
            return
        }
        appLog.log("setModel called with: \(mdl)")
        model = mdl
        result(nil)
    }

    /// Snapshot the selected provider and model together before a rewrite.
    func rewriteConfiguration() -> LLMService.Configuration {
        let provider = getProvider()
        return LLMService.Configuration(
            provider: provider,
            apiKey: getApiKey(),
            openRouterApiKey: getOpenRouterApiKey(),
            anthropicApiKey: getAnthropicApiKey(),
            customProviderApiKey: getCustomProviderApiKey(provider: provider),
            customProviderBaseUrl: getCustomProviderBaseUrl(provider: provider),
            model: model,
            customPrompt: getCustomPrompt(),
            context: getContext(),
            targetProfileInstruction: getTargetProfileInstruction(),
            screenshotAttachment: nil,
            accessibilityContext: nil,
            reasoningEffort: reasoningEffort,
            requestSpeed: requestSpeed
        )
    }
}
