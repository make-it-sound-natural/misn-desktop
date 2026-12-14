import Foundation

/// Recognizes explicit parameter rejections, independently of UI error text.
enum LLMCompatibility {
    enum Parameter: String {
        case reasoningEffort = "reasoning_effort"
        case responseFormat = "response_format"
        case serviceTier = "service_tier"
        case speed
        case outputEffort = "output_config.effort"

        var fieldNames: [String] {
            switch self {
            case .reasoningEffort:
                return ["reasoning_effort", "reasoning", "reasoning.effort"]
            case .speed:
                return [rawValue, "fast mode"]
            case .outputEffort:
                return [rawValue, "effort"]
            default:
                return [rawValue]
            }
        }
    }

    enum Rejection {
        case parameter
        case value
    }

    static func rejections(
        data: Data?,
        statusCode: Int,
        checking parameters: [Parameter]
    ) -> [Parameter: Rejection] {
        guard statusCode == 400 || statusCode == 422,
              let data = data,
              let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: data)
        else { return [:] }

        let error = envelope.error
        guard error.code != "insufficient_quota", error.code != "rate_limit_exceeded" else { return [:] }
        let message = error.message.lowercased()
        if let field = error.param {
            guard let parameter = parameters.first(where: { $0.fieldNames.contains(field) })
            else { return [:] }
            switch error.code {
            case "unsupported_parameter", "unknown_parameter", "unrecognized_request_argument":
                return [parameter: .parameter]
            case "unsupported_value", "invalid_value":
                return [parameter: .value]
            default:
                guard rejectionPhrases.contains(where: { message.contains($0) }) else { return [:] }
                return [parameter: rejectionKind(in: message)]
            }
        }

        var result: [Parameter: Rejection] = [:]
        for parameter in parameters {
            result[parameter] = explicitRejection(of: parameter, in: message)
        }
        return result
    }

    private static let rejectionPhrases = [
        "unsupported", "not supported", "not support", "unrecognized",
        "unknown parameter", "invalid value", "invalid parameter", "not permitted",
        "not allowed", "must be one of", "extra inputs are not permitted"
    ]

    private static func rejectionKind(in message: String) -> Rejection {
        let valueErrors = [
            "unsupported value", "invalid value", "must be one of", "supported values",
            "does not support 'none'", "does not support 'ultrafast'"
        ]
        return valueErrors.contains(where: { message.contains($0) }) ? .value : .parameter
    }

    private static func explicitRejection(
        of parameter: Parameter,
        in message: String
    ) -> Rejection? {
        // Tie the rejection to the field, not another error elsewhere in the
        // message (for example an invalid model mentioning request settings).
        let names = parameter.fieldNames
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        // `(?!\.\w)` keeps `reasoning` from matching a dotted sub-field such
        // as `reasoning.summary`; that error is about something else and
        // must not drop the whole object.
        let field = "(?<!\\.)[\"'`]?\\b(?:" + names + ")\\b(?!\\.\\w)[\"'`]?"
        let before = "(?:unsupported|invalid)(?: value| parameter)?" +
            "|unknown parameter|unrecognized (?:parameter|request argument)|" +
            "does not support|doesn't support"
        let after = "unsupported|not supported|not allowed|extra inputs are not permitted|" +
            "not permitted|must be one of|does not support(?: '[^']+')?"
        let patterns = [
            "(?:" + before + ")(?: for| supplied)?[ :]*(?:the )?" + field,
            field + "(?: parameter| value)?[ :]*(?:is |are )?(?:" + after + ")"
        ]
        // A single response can reject one field and just the value of another.
        for pattern in patterns {
            if let range = message.range(of: pattern, options: .regularExpression) {
                return rejectionKind(in: String(message[range]))
            }
        }
        return nil
    }

    private struct ErrorEnvelope: Decodable {
        let error: APIError
    }

    private struct APIError: Decodable {
        let message: String
        let param: String?
        let code: String?

        enum CodingKeys: String, CodingKey { case message, param, code }

        init(from decoder: Decoder) throws {
            if let text = try? decoder.singleValueContainer().decode(String.self) {
                message = text
                param = nil
                code = nil
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            message = try container.decodeIfPresent(String.self, forKey: .message) ?? ""
            param = try container.decodeIfPresent(String.self, forKey: .param)
            // Gateways also use numeric HTTP codes in this field.
            code = try? container.decode(String.self, forKey: .code)
        }
    }
}
