import Foundation

/// One HTTP dialect for a rewrite request: how to build it, how to read
/// the variants from a successful response, and whether a rejected request
/// can be sent again in a reduced form.
protocol LLMWireFormat {
    /// Cache only fallback formats that produced usable variants.
    var isReduced: Bool { get }

    /// `nil` when the URL or the JSON body cannot be built.
    func makeRequest(
        text: String,
        config: LLMService.Configuration,
        systemInstructions: String
    ) -> URLRequest?

    /// The system instructions as `makeRequest` sends them: a format can add
    /// its own section.
    func sentInstructions(_ systemInstructions: String) -> String

    /// The marker text with the four variants, or the message to show. A chat
    /// provider can also answer with nothing but the new text, which comes back
    /// as it is.
    /// - Parameter selectedText: The text that the model has rewritten.
    func variantsContent(
        from data: Data,
        rewriting selectedText: String
    ) -> Result<String, LLMResponseFailure>

    /// What the model has written, for the request record, when the variants
    /// came in another form than the schema asks for.
    func looseAnswer(in data: Data) -> String?

    /// The format to retry with after a non-200 response, or `nil` when
    /// the error should be reported as is.
    func retrying(
        afterErrorData data: Data?,
        statusCode: Int,
        config: LLMService.Configuration
    ) -> LLMWireFormat?
}

extension LLMWireFormat {
    func looseAnswer(in data: Data) -> String? { nil }

    func sentInstructions(_ systemInstructions: String) -> String {
        systemInstructions
    }
}

/// Only the optional settings can change between attempts. Keeping the
/// original configuration out of the cache also keeps out keys and user text.
struct LLMRequestOptions: Equatable {
    var speed: RequestSpeed
    var effort: ReasoningEffort?

    init(config: LLMService.Configuration) {
        // Compare the actual wire values so a retry always changes the body.
        let anthropic = config.provider == AppDefaults.anthropicProvider
        speed = anthropic && config.requestSpeed == .ultrafast ? .fast : config.requestSpeed
        effort = anthropic && config.reasoningEffort == .none ? .low : config.reasoningEffort
    }

    mutating func reduce(
        speedRejection: LLMCompatibility.Rejection?,
        effortRejection: LLMCompatibility.Rejection?
    ) {
        if let rejection = speedRejection {
            speed = rejection == .value && speed == .ultrafast ? .fast : .standard
        }
        if let rejection = effortRejection, let current = effort {
            effort = rejection == .value && current != .low ? .low : nil
        }
    }
}

/// Direct providers use different field names but share the retry policy.
protocol DirectLLMWireFormat: LLMWireFormat {
    var fallback: LLMRequestOptions? { get set }
    var speedField: LLMCompatibility.Parameter { get }
    var effortField: LLMCompatibility.Parameter { get }
}

extension DirectLLMWireFormat {
    var isReduced: Bool { fallback != nil }

    func retrying(
        afterErrorData data: Data?,
        statusCode: Int,
        config: LLMService.Configuration
    ) -> LLMWireFormat? {
        let rejected = LLMCompatibility.rejections(
            data: data, statusCode: statusCode, checking: [speedField, effortField]
        )
        let current = fallback ?? LLMRequestOptions(config: config)
        var next = current
        next.reduce(speedRejection: rejected[speedField], effortRejection: rejected[effortField])
        // Each setting can step down at most twice. Never resend the same body.
        guard next != current else { return nil }
        var copy = self
        copy.fallback = next
        return copy
    }
}

struct LLMResponseFailure: Error {
    static let emptyRewrite = Self(
        message: "The model returned an empty rewrite.",
        logName: "Empty rewrite"
    )
    static let unexpectedAnswer = Self(
        message: "The model returned an unexpected answer.",
        logName: "Unexpected answer"
    )
    static let cutOff = Self(
        message: "The response was cut off before it finished.",
        logName: "Answer cut off"
    )

    let message: String
    /// What the model has written, for the request record.
    var answer: String?
    /// What the log calls the failure.
    var logName = "Unusable answer"
}

/// A caseless enum because Swift cannot call a static method declared in a
/// protocol extension on the protocol itself.
enum LLMWireFormatFactory {
    static func forProvider(_ provider: String) -> LLMWireFormat {
        if provider == AppDefaults.openAiProvider {
            return OpenAIResponsesFormat()
        }
        if provider == AppDefaults.anthropicProvider {
            return AnthropicMessagesFormat()
        }
        return ChatCompletionsFormat(provider: provider)
    }
}

/// Formats reduced after a model rejected a parameter, kept for the process
/// lifetime so later requests with the same settings skip the failed
/// attempt and a second screenshot upload.
///
/// Read when a request starts and written from the URLSession callback
/// queue, so access goes through a lock.
final class LLMReducedFormatCache {
    struct Key: Hashable {
        let provider: String
        let customProviderBaseUrl: String?
        let model: String
        /// A rejected `none` says nothing about `low`, so each effort is
        /// remembered separately.
        let reasoningEffort: ReasoningEffort
        let requestSpeed: RequestSpeed

        init(config: LLMService.Configuration) {
            provider = config.provider
            customProviderBaseUrl = config.customProviderBaseUrl
            model = config.model
            reasoningEffort = config.reasoningEffort
            requestSpeed = config.requestSpeed
        }
    }

    private let lock = NSLock()
    private var formats: [Key: LLMWireFormat] = [:]

    func format(for key: Key) -> LLMWireFormat? {
        lock.lock()
        defer { lock.unlock() }
        return formats[key]
    }

    func store(_ format: LLMWireFormat, for key: Key) {
        lock.lock()
        defer { lock.unlock() }
        formats[key] = format
    }
}
