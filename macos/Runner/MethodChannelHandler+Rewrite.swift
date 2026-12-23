import FlutterMacOS

// MARK: - A rewrite that the window has started
extension MethodChannelHandler {
    func handleGenerateVariants(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let text = call.arguments as? String else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Text must be a string",
                details: nil
            ))
            return
        }
        onGenerateVariants?(text) { outcome in
            // On the main queue like every message, so that the window hears of
            // the end of this rewrite before it hears of the next one.
            DispatchQueue.main.async { result(Self.answer(to: outcome)) }
        }
    }

    func handleCancelRewrite(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        onCancelRewrite?()
        result(nil)
    }

    /// The text, or an error from which Dart makes a `RewriteFailure`.
    static func answer(to outcome: Result<String, RewriteEnd>) -> Any {
        switch outcome {
        case .success(let fullContent):
            return fullContent
        case .failure(.failed(let failure)):
            return FlutterError(
                code: "API_ERROR",
                message: failure.message,
                details: failure.arguments
            )
        case .failure(.cancelled):
            return FlutterError(code: "CANCELLED", message: nil, details: nil)
        }
    }
}
