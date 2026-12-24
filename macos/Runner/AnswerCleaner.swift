import Foundation

/// Removes what a model puts around its texts, unless the selected text has it
/// as well.
struct AnswerCleaner {
    /// The text that the model has rewritten.
    let selectedText: String

    /// Without rules, indents, code fences and quotes around the texts of
    /// marker lines or a list.
    func withoutDecoration(_ texts: [String]) -> [String] {
        let selection = selectedText.trimmed
        var texts = texts
        if !Self.endsWithRule(selection) {
            // A line of dashes before the next label
            for index in texts.indices.dropLast() {
                texts[index] = Self.withoutLastRule(texts[index])
            }
        }
        if selectedText.range(
            of: #"(?m)^[ \t]+\S"#, options: .regularExpression
        ) == nil {
            texts = texts.map(Self.withoutIndent)
        }
        texts = texts.map(\.trimmed)
        if !selection.hasPrefix("```") {
            texts = texts.map(Self.withoutFence)
        }
        for (start, end) in [("\"", "\""), ("“", "”")]
        where !selection.hasPrefix(start) {
            texts = Self.withoutQuotes(texts, start: start, end: end)
        }
        return selection.hasPrefix(">") ? texts : Self.withoutQuoteSigns(texts)
    }

    private static let rule = #"(?:^|\n)[ \t]*(?:-{3,}|\*{3,}|_{3,})\s*$"#

    private static func endsWithRule(_ text: String) -> Bool {
        text.range(of: rule, options: .regularExpression) != nil
    }

    private static func withoutLastRule(_ text: String) -> String {
        text.replacingOccurrences(
            of: rule, with: "", options: .regularExpression
        )
    }

    /// The first line stands behind the label, and a list indents the others.
    private static func withoutIndent(_ text: String) -> String {
        let lines = text.components(separatedBy: "\n")
        let indent = lines.dropFirst().filter { !$0.isBlank }
            .map { $0.prefix { $0 == " " || $0 == "\t" }.count }.min() ?? 0
        return ([lines[0]] + lines.dropFirst().map {
            String($0.dropFirst(indent))
        }).joined(separator: "\n")
    }

    /// Only when all the texts have the quotes: they are not a part of the text
    /// then.
    private static func withoutQuotes(
        _ texts: [String],
        start: String,
        end: String
    ) -> [String] {
        let written = texts.filter { !$0.isEmpty }
        let areQuoted = written.count > 1 && written.allSatisfy {
            $0.count > 1 && $0.hasPrefix(start) && $0.hasSuffix(end)
                && !$0.dropFirst().dropLast().contains(start)
        }
        return areQuoted
            ? texts.map { String($0.dropFirst().dropLast()) } : texts
    }

    /// `> ` before every line of all the texts.
    private static func withoutQuoteSigns(_ texts: [String]) -> [String] {
        let lines = texts.map { $0.components(separatedBy: "\n") }
        let written = lines.filter { $0 != [""] }
        guard written.count > 1,
              written.joined().allSatisfy({ $0.hasPrefix(">") }) else {
            return texts
        }
        return lines.map { lines in
            lines.map {
                String($0.dropFirst($0.hasPrefix("> ") ? 2 : 1))
            }.joined(separator: "\n")
        }
    }

    /// Without the one code fence that a model has put around the text.
    static func withoutFence(_ text: String) -> String {
        let parts = text.trimmed.components(separatedBy: "```")
        guard parts.count == 3, parts[0].isEmpty, parts[2].isEmpty,
              let lineEnd = parts[1].firstIndex(where: \.isNewline),
              // "json" and the like, not a line of the text.
              parts[1][..<lineEnd].trimmed.allSatisfy(\.isLetter) else {
            return text
        }
        return parts[1][lineEnd...].trimmed
    }

    /// Without what a reasoning model writes before its answer. Some servers
    /// leave it there, a few of them without the first tag.
    func withoutThoughts(_ answer: String) -> String {
        let end = answer.range(of: "</think>")
        let rest = end.map { answer[$0.upperBound...] } ?? ""
        let endsLine = rest.prefix(while: \.isWhitespace)
            .contains(where: \.isNewline)
        // The user can write about the tags. Only a model puts the last one at
        // the end of a line and its answer below.
        let hasOwnTags = selectedText.contains("<think>")
            || selectedText.contains("</think>")

        if answer.trimmed.hasPrefix("<think>") {
            return hasOwnTags && !endsLine ? answer : rest.trimmed
        }
        guard let end, endsLine, !hasOwnTags,
              !answer[..<end.lowerBound].contains("<think>") else {
            return answer
        }
        return rest.trimmed
    }
}
