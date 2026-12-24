import Foundation

/// The names of the four variants, in the order of the marker text. The raw
/// values are the keys of the JSON object that the model returns.
enum VariantName: String, CaseIterable, CodingKey {
    case balanced, casual, formal, concise

    /// The line before the text of the variant in the marker text.
    var marker: String { "---\(rawValue.uppercased())---" }
}

/// The four rewrite variants the model returns as one JSON object.
struct CorrectionVariantsJSON: Decodable {
    private let texts: [VariantName: String]

    /// A variant that is not in `texts` is blank.
    init(texts: [VariantName: String]) {
        self.texts = texts
    }

    /// Fails when a variant is missing or is not a text.
    init(from decoder: Decoder) throws {
        let object = try decoder.container(keyedBy: VariantName.self)
        texts = try Dictionary(uniqueKeysWithValues: VariantName.allCases.map {
            ($0, try object.decode(String.self, forKey: $0))
        })
    }

    /// The marker text, or a failure when all the variants are blank.
    var content: Result<String, LLMResponseFailure> {
        let texts = textsWithoutMarkers
        let content = Self.markerContent(texts)
        guard texts.allSatisfy(\.isBlank) else { return .success(content) }
        var failure = LLMResponseFailure.emptyRewrite
        failure.answer = content
        return .failure(failure)
    }

    /// The marker text `LLMService.extractVariant` reads.
    var markerContent: String { Self.markerContent(textsWithoutMarkers) }

    /// The variants without any text, for the log.
    var blankNames: [VariantName] {
        zip(VariantName.allCases, textsWithoutMarkers)
            .filter(\.1.isBlank).map(\.0)
    }

    private static func markerContent(_ texts: [String]) -> String {
        zip(VariantName.allCases, texts)
            .map { "\($0.marker)\n\($1)" }
            .joined(separator: "\n\n")
    }

    private var textsWithoutMarkers: [String] {
        VariantName.allCases.map {
            Self.withoutMarkers(texts[$0] ?? "", of: $0)
        }
    }

    /// The text of one variant without markers, because `extractVariant` would
    /// cut it at one. A custom prompt can make the model write all the marker
    /// lines inside a value; then only the section of this variant is kept.
    ///
    /// Only capitals count: nothing cuts a text at `---Casual---`.
    private static func withoutMarkers(
        _ text: String,
        of name: VariantName
    ) -> String {
        let markers = VariantName.allCases.map(\.marker)
        let anyMarker = markers.joined(separator: "|")
        var section = text
        if let start = text.range(
            of: "(?m)^" + name.marker, options: .regularExpression
        ) {
            section = String(text[start.upperBound...])
            if let end = section.range(
                of: "(?m)^(?:\(anyMarker))", options: .regularExpression
            ) {
                section = String(section[..<end.lowerBound])
            }
            section = section.trimmed
        }
        return section.replacingOccurrences(
            of: anyMarker, with: "", options: .regularExpression
        )
    }

    /// JSON Schema for the object above. Computed because a stored
    /// `[String: Any]` static is not `Sendable`.
    static var jsonSchema: [String: Any] {
        let names = VariantName.allCases.map(\.rawValue)
        return [
            "type": "object",
            "properties": Dictionary(uniqueKeysWithValues: names.map {
                ($0, ["type": "string"])
            }),
            "required": names,
            "additionalProperties": false
        ]
    }
}

extension StringProtocol {
    /// Without white space and line breaks at both ends.
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Whether there is nothing but white space and line breaks.
    var isBlank: Bool { trimmed.isEmpty }
}
