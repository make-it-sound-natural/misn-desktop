import Foundation

/// Identifies the app build that sent the request.
struct AppBuildInfo: Encodable {
    let version: String
    let build: String
    let bundleId: String

    static let current = AppBuildInfo(
        version: Bundle.main.object(
            forInfoDictionaryKey: "CFBundleShortVersionString"
        ) as? String ?? "",
        build: Bundle.main.object(
            forInfoDictionaryKey: "CFBundleVersion"
        ) as? String ?? "",
        bundleId: Bundle.main.bundleIdentifier ?? ""
    )
}

/// Where a rewrite started and what Accessibility context it collected.
enum RequestOrigin {
    case rewrite
    case shortcut(capture: RequestCapture?)

    var source: String {
        switch self {
        case .rewrite: return "rewrite"
        case .shortcut: return "shortcut"
        }
    }

    var capture: RequestCapture? {
        switch self {
        case .rewrite: return nil
        case .shortcut(let capture): return capture
        }
    }
}

/// The request data eligible for recording.
struct RecordedRequest {
    let origin: RequestOrigin
    let provider: String
    let model: String
    let reasoningEffort: ReasoningEffort
    let requestSpeed: RequestSpeed
    let systemPrompt: String
    let userText: String
    let screenshot: LLMService.ScreenshotAttachment?
}

/// The JSON stored for a request, with optional keys omitted when absent.
struct RequestRecord: Encodable {
    /// The actual start time, encoded as ISO-8601 UTC with milliseconds.
    struct Timestamp: Encodable {
        let date: Date

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(Self.makeFormatter().string(from: date))
        }

        static func makeFormatter() -> ISO8601DateFormatter {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [
                .withInternetDateTime, .withFractionalSeconds
            ]
            return formatter
        }
    }

    /// The sent request and the name of its saved screenshot, if any.
    struct Request: Encodable {
        let provider: String
        let model: String
        let reasoningEffort: String
        let requestSpeed: String
        /// Replaced when a retry sends different instructions.
        var systemPrompt: String
        let userText: String
        var screenshotFile: String?
    }

    /// The result and the variant chosen for pasting.
    struct Response: Encodable {
        var fullContent: String?
        var pastedVariant: String?
        var error: String?
    }

    let app: AppBuildInfo
    let source: String
    let startedAt: Timestamp
    var request: Request
    let capture: RequestCapture?
    var response: Response?

    init(app: AppBuildInfo, startedAt: Date, request: RecordedRequest) {
        self.app = app
        self.startedAt = Timestamp(date: startedAt)
        source = request.origin.source
        capture = request.origin.capture
        self.request = Request(
            provider: request.provider,
            model: request.model,
            reasoningEffort: request.reasoningEffort.rawValue,
            requestSpeed: request.requestSpeed.rawValue,
            systemPrompt: request.systemPrompt,
            userText: request.userText
        )
    }
}
