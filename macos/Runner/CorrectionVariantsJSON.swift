import Foundation

/// The four rewrite variants the model returns as one JSON object.
struct CorrectionVariantsJSON: Decodable {
    let balanced: String
    let casual: String
    let formal: String
    let concise: String

    /// What a wire format returns: the marker text, or the message to show when
    /// the model has left all the variants blank.
    var content: Result<String, LLMResponseFailure> {
        texts.allSatisfy(\.isBlank)
            ? .failure(.emptyRewrite)
            : .success(markerContent)
    }

    /// The marker text `LLMService.extractVariant` reads.
    var markerContent: String {
        let texts = self.texts
        return """
        ---BALANCED---
        \(texts[0])

        ---CASUAL---
        \(texts[1])

        ---FORMAL---
        \(texts[2])

        ---CONCISE---
        \(texts[3])
        """
    }

    private var texts: [String] {
        [
            ("balanced", balanced), ("casual", casual),
            ("formal", formal), ("concise", concise)
        ].map(LooseVariantsReader.withoutMarkers)
    }

    /// JSON Schema for the object above. Computed because a stored
    /// `[String: Any]` static is not `Sendable`.
    static var jsonSchema: [String: Any] {
        [
            "type": "object",
            "properties": [
                "balanced": ["type": "string"],
                "casual": ["type": "string"],
                "formal": ["type": "string"],
                "concise": ["type": "string"]
            ],
            "required": ["balanced", "casual", "formal", "concise"],
            "additionalProperties": false
        ]
    }
}

/// Reads the four variants from an answer that need not keep to the schema,
/// because not every provider sees to that.
///
/// The JSON object can stand in a code fence or between words, lack a variant
/// or be cut off. Marker lines or a list can come instead of it. Nothing of the
/// form may get into the text of the user.
enum LooseVariantsReader {
    private static let appLog = AppLog(category: "LooseVariantsReader")
    private static let name = "(?i:balanced|casual|formal|concise)"
    private static let marker = "---\(name)---"

    /// The marker text, the answer itself when it shows no trace of the form,
    /// or the message to show. A variant that is not there is blank.
    static func content(
        of answer: String
    ) -> Result<String, LLMResponseFailure> {
        let answer = withoutFence(withoutThoughts(answer))
        if let variants = object(in: answer) { return variants.content }

        appLog.log("The answer does not keep to the schema")
        let markers = ranges(of: marker, in: answer)
        let found = variants(textsByName(in: answer))
            ?? variants(texts(after: markers, in: answer))
        if let found { return found.content }
        if answer.isBlank { return .failure(.emptyRewrite) }
        if showsForm(answer) { return .failure(.unexpectedAnswer) }
        return variants(textsInList(answer))?.content ?? .success(answer)
    }

    /// The text of a variant in the JSON without marker lines, which a custom
    /// prompt can ask for. In the marker text one would end the variant there.
    static func withoutMarkers(name: String, text: String) -> String {
        texts(after: ranges(of: "(?m)^" + marker, in: text), in: text)[name]
            ?? text.replacingOccurrences(
                of: marker, with: "", options: .regularExpression
            )
    }

    /// The object that the schema asks for, whatever stands around it.
    private static func object(in answer: String) -> CorrectionVariantsJSON? {
        guard let start = answer.firstIndex(of: "{"),
              let end = answer[start...].lastIndex(of: "}") else { return nil }
        return try? JSONDecoder().decode(
            CorrectionVariantsJSON.self, from: Data(answer[start...end].utf8)
        )
    }

    private static func variants(
        _ texts: [String: String]
    ) -> CorrectionVariantsJSON? {
        texts.isEmpty ? nil : CorrectionVariantsJSON(
            balanced: texts["balanced"] ?? "",
            casual: texts["casual"] ?? "",
            formal: texts["formal"] ?? "",
            concise: texts["concise"] ?? ""
        )
    }

    /// The texts that stand there as `"name": "text"`, even when the JSON
    /// around them is broken. A variant with two different texts has none: one
    /// can be a draft, or belong to a request that the model has made up.
    private static func textsByName(in answer: String) -> [String: String] {
        // Possessive, or a quote that is not escaped would take minutes.
        let string = #""(?:[^"\\]++|\\.)*+""#
        // The next name or the end has to follow. Otherwise such a quote stands
        // inside the text, and the text would be cut there.
        let end = #"(?=\s*+(?:,\s*"\w*"?\s*(?::|$)|,?\s*\}(?!")|,?\s*$))"#
        let pair = #""\#(name)"\s*:\s*(?:\#(string)\#(end)|")"#
        let found = ranges(of: pair, in: answer).map { range in
            let parts = answer[range].split(
                separator: ":", maxSplits: 1, omittingEmptySubsequences: false
            )
            return (key(parts[0]), text(ofLiteral: parts[1]))
        }
        return Dictionary(found) { $0 == $1 ? $0 : nil }.compactMapValues { $0 }
    }

    /// JSON forbids an escaped apostrophe and a line break as it is, but models
    /// write both.
    private static func text(ofLiteral literal: Substring) -> String? {
        let escaped = literal.trimmed
            .replacingOccurrences(
                of: #"(\\[^'])|\\(?=')"#, with: "$1",
                options: .regularExpression
            )
            .unicodeScalars.map {
                $0.value < 0x20
                    ? String(format: "\\u%04x", $0.value) : String($0)
            }
            .joined()
        let decoded = try? JSONDecoder().decode(
            [String].self, from: Data("[\(escaped)]".utf8)
        )
        return decoded?.first
    }

    /// The texts of a list like `1. balanced: text`. The prompt describes the
    /// variants as one, so a model that has not seen the schema writes it. A
    /// plain text can hold some of the names as well, but hardly all four.
    private static func textsInList(_ answer: String) -> [String: String] {
        let label = #"(?m)^[ \t\d.)*_`#-]*+\#(name)[ \t*_`]*+(?::[*_]*|$)"#
        let labels = ranges(of: label, in: answer)
        let found = texts(after: labels, in: answer)
        return labels.count == 4 && found.count == 4 ? found : [:]
    }

    private static func texts(
        after labels: [Range<String.Index>],
        in answer: String
    ) -> [String: String] {
        guard let first = labels.first, let last = labels.last else {
            return [:]
        }

        // A code fence around all of them closes after the last text.
        let fence = answer[..<first.lowerBound].contains("```")
            ? answer.range(
                of: "\n```", options: [.backwards, .literal],
                range: last.upperBound..<answer.endIndex
            )
            : nil
        let ends = labels.dropFirst().map(\.lowerBound)
            + [fence?.lowerBound ?? answer.endIndex]
        let found = zip(labels, ends).map { label, end in
            let text = answer[label.upperBound..<end].trimmed
            return (key(answer[label]), withoutFence(text))
        }
        return Dictionary(found) { $0 == $1 ? $0 : "" }
    }

    /// Whether the answer is JSON, or a part of it, in a shape that nobody has
    /// asked for. A parser would overflow the stack when a model repeats an
    /// opening bracket without end.
    private static func showsForm(_ answer: String) -> Bool {
        let signs = [
            // "casual": and "style": "casual" after a brace
            #"(?s)^[^{]*\{.*["']\#(name)\\*["']\s*:"#,
            #"(?s)^[^{]*\{.*["']\s*:\s*\\*["']\#(name)\\*["']"#,
            // {casual:
            #"\{[^\w{}]*\#(name)[^{}\n:]*:"#,
            // {"text": and ["text" at the start, or nothing but brackets
            #"^\s*+(?:```\w*)?[\s"]*+(?:[\[{][\s\[{]*+\\*["']|[\s\[\]{}]*+$)"#
        ]
        return signs.contains { !ranges(of: $0, in: answer).isEmpty }
    }

    /// Without what a reasoning model writes before its answer. Some servers
    /// leave it there, a few of them without the first tag.
    private static func withoutThoughts(_ answer: String) -> String {
        let thoughts =
            #"(?s)^\s*<think>.*?(?:</think>|\z)\s*|^.*?</think>\s*?\n\s*"#
        return answer.replacingOccurrences(
            of: thoughts, with: "", options: .regularExpression
        )
    }

    /// Without the one code fence that a model has put around the text.
    private static func withoutFence(_ text: String) -> String {
        let parts = text.trimmed.components(separatedBy: "```")
        guard parts.count == 3, parts[0].isEmpty, parts[2].isEmpty,
              let lineEnd = parts[1].firstIndex(where: \.isNewline),
              // "json" and the like, not a line of the text.
              parts[1][..<lineEnd].trimmed.allSatisfy(\.isLetter) else {
            return text
        }
        return parts[1][lineEnd...].trimmed
    }

    private static func ranges(
        of pattern: String,
        in answer: String
    ) -> [Range<String.Index>] {
        let all = NSRange(answer.startIndex..., in: answer)
        let matches = try? NSRegularExpression(pattern: pattern)
            .matches(in: answer, range: all)
        return (matches ?? []).compactMap { Range($0.range, in: answer) }
    }

    private static func key(_ mention: Substring) -> String {
        mention.filter(\.isLetter).lowercased()
    }
}

private extension StringProtocol {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isBlank: Bool { trimmed.isEmpty }
}
