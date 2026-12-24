import Foundation

/// Reads the four variants from an answer that need not keep to the schema,
/// because not every provider sees to that.
///
/// The JSON object can stand in a code fence or between words, lack a variant
/// or be cut off. Marker lines or a list can come instead of it. An answer that
/// shows the form but cannot be read is refused.
///
/// The text of the user can look like the form as well. What the selected text
/// has itself is therefore no sign of the form.
struct LooseVariantsReader {
    /// The text that the model has rewritten.
    let selectedText: String
    /// Whether the provider has stopped the answer at the token limit.
    var isCutOff = false

    private var cleaner: AnswerCleaner { .init(selectedText: selectedText) }

    private static let appLog = AppLog(category: "LooseVariantsReader")

    private enum Form: String {
        case object
        case objectAmongText = "object among other text"
        case brokenObject = "broken object"
        case markers = "marker lines"
        case list
        case plainText = "plain text"
    }

    /// The marker text, the answer itself when it shows no trace of the form,
    /// or the message to show. A variant that is not there is blank.
    func content(of answer: String) -> Result<String, LLMResponseFailure> {
        do {
            let result = try read(answer)
            return isCutOff ? result.mapError { _ in .cutOff } : result
        } catch {
            // The check has not run, so nobody knows what the answer holds.
            Self.appLog.log(
                "Error: Could not check the answer: " +
                "\((error as NSError).domain) \((error as NSError).code)"
            )
            return .failure(.unexpectedAnswer)
        }
    }

    /// Whether the answer is the object of the schema and nothing else.
    static func isStrict(_ answer: String) -> Bool {
        decoded(answer[...]) != nil
    }

    private func read(
        _ answer: String
    ) throws -> Result<String, LLMResponseFailure> {
        let answer = cleaner.withoutThoughts(answer)
        if let variants = object(in: answer) {
            return content(
                of: variants,
                readAs: Self.isStrict(answer) ? .object : .objectAmongText
            )
        }
        let unfenced = AnswerCleaner.withoutFence(answer)
        if let (texts, form) = try labeledTexts(in: unfenced) {
            return content(of: .init(texts: texts), readAs: form)
        }
        if answer.isBlank { return .failure(.emptyRewrite) }
        // An object can have a name in every line as well.
        if try showsObject(answer) { return .failure(.unexpectedAnswer) }
        if let texts = try textsInList(unfenced) {
            return content(of: .init(texts: texts), readAs: .list)
        }
        if try showsList(unfenced) { return .failure(.unexpectedAnswer) }
        Self.appLog.log("Read as \(Form.plainText.rawValue)")
        if isCutOff { return .failure(.cutOff) }
        let hasOwnFence = selectedText.trimmed.hasPrefix("```")
        return .success(hasOwnFence ? answer : unfenced)
    }

    private func content(
        of variants: CorrectionVariantsJSON,
        readAs form: Form
    ) -> Result<String, LLMResponseFailure> {
        let blank = variants.blankNames.map(\.rawValue)
        Self.appLog.log(
            "Read as \(form.rawValue), blank variants: " +
            (blank.isEmpty ? "none" : blank.joined(separator: ", "))
        )
        return variants.content
    }

    /// The names that the selected text does not have. Only they can show that
    /// the model has written the form.
    private var foreignNames: Set<VariantName> {
        Set(VariantName.allCases.filter {
            selectedText.range(of: $0.rawValue, options: .caseInsensitive)
                == nil
        })
    }

    private func labeledTexts(
        in answer: String
    ) throws -> (texts: [VariantName: String], form: Form)? {
        let markers = try Self.labels(Self.markerLabel, in: answer)
        let markerTexts = isForm(markers.map(\.name))
            ? texts(after: markers, in: answer) : [:]
        // Marker lines can stand inside of the JSON, and JSON inside of the
        // texts after marker lines. The outer form comes first.
        let isMarkerFirst = markers.first.map {
            !answer[..<$0.range.lowerBound].contains("{")
        }
        if isMarkerFirst == true, !markerTexts.isEmpty {
            return (markerTexts, .markers)
        }
        let pairs = try textsByName(in: answer)
        if !pairs.isEmpty { return (pairs, .brokenObject) }
        return markerTexts.isEmpty ? nil : (markerTexts, .markers)
    }

    /// A plain text can hold some of the names as well, but hardly all four.
    private func textsInList(
        _ answer: String
    ) throws -> [VariantName: String]? {
        let items = try Self.labels(Self.listLabel, in: answer)
        guard Self.areAllNamesOnce(items), try !isSelectionList else {
            return nil
        }
        return texts(after: items, in: answer)
    }

    private func isForm(_ names: [VariantName]) -> Bool {
        !foreignNames.isDisjoint(with: names)
    }

    private var isSelectionList: Bool {
        get throws {
            Self.areAllNamesOnce(
                try Self.labels(Self.lineStart, in: selectedText)
            )
        }
    }
}

// MARK: - JSON

private extension LooseVariantsReader {
    static func decoded(_ json: Substring) -> CorrectionVariantsJSON? {
        try? JSONDecoder().decode(
            CorrectionVariantsJSON.self, from: Data(json.utf8)
        )
    }

    /// The object that the schema asks for, whatever stands around it.
    func object(in answer: String) -> CorrectionVariantsJSON? {
        guard let start = answer.firstIndex(of: "{"),
              let end = answer[start...].lastIndex(of: "}") else { return nil }
        return Self.decoded(answer[start...end])
    }

    /// The texts that stand there as `"name": "text"`, even when the JSON
    /// around them is broken. A variant with two different texts has none: one
    /// can be a draft, or belong to a request that the model has made up.
    func textsByName(in answer: String) throws -> [VariantName: String] {
        // Possessive, or a quote that is not escaped would take minutes.
        let string = #""(?:[^"\\]++|\\.)*+""#
        // The next name or the end has to follow. Otherwise such a quote stands
        // inside the text, and the text would be cut there. A name of several
        // words needs its colon, or it could be a part of the text.
        let next = #",\s*"(?:\w*"?\s*(?::|$)|\w[\w -]*+"\s*:)"#
        let end = #"(?=\s*+(?:\#(next)|,?\s*\}(?!")|,?\s*$))"#
        // The second group is missing when the text is broken.
        let pair = #""\#(Self.name)"\s*:\s*(?:(\#(string))\#(end)|")"#

        let matches = try Self.matches(of: pair, in: answer)
        let found = matches.compactMap { match in
            Self.name(in: match, of: answer).map { name in
                (name, Range(match.range(at: 2), in: answer)
                    .flatMap { Self.text(ofLiteral: answer[$0]) })
            }
        }
        guard isForm(found.map(\.0)) else { return [:] }
        if matches.count == 1,
           let range = Range(matches[0].range, in: answer),
           Self.isBetweenWords(range, in: answer) {
            return [:]
        }
        return Dictionary(found) { $0 == $1 ? $0 : nil }.compactMapValues { $0 }
    }

    /// Whether the object with this pair stands inside of a sentence.
    static func isBetweenWords(
        _ pair: Range<String.Index>,
        in answer: String
    ) -> Bool {
        guard let start = answer[..<pair.lowerBound].firstIndex(of: "{"),
              let end = answer[pair.upperBound...].lastIndex(of: "}") else {
            return false
        }
        return answer[..<start].contains(where: \.isLetter)
            && answer[end...].contains(where: \.isLetter)
    }

    /// JSON forbids an escaped apostrophe and a line break as it is, but models
    /// write both.
    static func text(ofLiteral literal: Substring) -> String? {
        let escaped = literal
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

    /// Whether the answer is JSON, or a part of it, in a shape that nobody has
    /// asked for. A parser would overflow the stack when a model repeats an
    /// opening bracket without end.
    func showsObject(_ answer: String) throws -> Bool {
        // Nothing but brackets
        var signs = [#"^\s*+(?:```\w*)?[\s"]*+[\s\[\]{}]*+$"#]
        // The user's own JSON stays JSON, and only a model that writes to a
        // text without any brackets has made them up.
        if !selectedText.contains(where: "{[".contains) {
            signs += [
                // {"text": anywhere
                #"\{\s*+\\*["'][^"'\n]*+["']\s*+:"#,
                // {"text and ["text at the start
                #"^\s*+(?:```\w*)?[\s"]*+[\[{][\s\[{]*+\\*["']"#,
                // Numbers in brackets
                #"^\s*+(?:```\w*)?\s*+\[(?:[\s\[\]{},:.\d+-]|true|"#
                    + #"false|null)*+(?:```)?\s*+$"#
            ]
        }
        for sign in signs {
            let matches = try Self.matches(of: sign, in: answer)
            if !matches.isEmpty { return true }
        }

        guard let brace = answer.firstIndex(of: "{") else { return false }
        let object = String(answer[brace...])
        for sign in [
            // "casual": and "style": "casual"
            #"["']\#(Self.name)\\*["']\s*:"#,
            #"["']\s*:\s*\\*["']\#(Self.name)\\*["']"#,
            // {casual:
            #"\{[^\w{}]*\#(Self.name)[^{}\n:]*:"#
        ] where isForm(try Self.labels(sign, in: object).map(\.name)) {
            return true
        }
        return false
    }
}

// MARK: - Marker lines and lists

private extension LooseVariantsReader {
    struct Label {
        let name: VariantName
        let range: Range<String.Index>
    }

    static let name =
        "(?i:(\(VariantName.allCases.map(\.rawValue).joined(separator: "|"))))"
    /// `---BALANCED---`, also in bold or as a heading.
    static let markerLabel = #"(?m)^[ \t*_`#>]*+---\#(name)---(?:[*_]|`(?!``))*+"#
    /// `1. balanced:`. The prompt describes the variants as a list, so a model
    /// that has not seen the schema writes one.
    static let listLabel =
        #"(?m)^[ \t\d.)*_`#-]*+\#(name)[ \t*_`]*+(?::[*_]*|$)"#
    /// A line that starts with a name, whatever signs stand around it.
    static let lineStart = #"(?m)^[^\w\n]*+(?:\d+[^\w\n]++)?+\#(name)\b"#

    static func labels(
        _ pattern: String,
        in text: String
    ) throws -> [Label] {
        try matches(of: pattern, in: text).compactMap { match in
            guard let name = name(in: match, of: text),
                  let range = Range(match.range, in: text) else { return nil }
            return Label(name: name, range: range)
        }
    }

    static func areAllNamesOnce(_ labels: [Label]) -> Bool {
        labels.count == VariantName.allCases.count
            && Set(labels.map(\.name)).count == labels.count
    }

    /// Whether the answer is a list of the variants that cannot be read: cut
    /// off, or with labels in a form that nobody knows.
    func showsList(_ answer: String) throws -> Bool {
        let first = #"^\W*1[^\w\n]++\#(Self.name)\b(?![ \t]+\w)"#
        if isForm(try Self.labels(first, in: answer).map(\.name)) {
            return true
        }
        let lines = try Self.labels(Self.lineStart, in: answer)
        let isList = try !isSelectionList
        return isList && Self.areAllNamesOnce(lines)
    }

    func texts(
        after labels: [Label],
        in answer: String
    ) -> [VariantName: String] {
        guard let first = labels.first, let last = labels.last else {
            return [:]
        }

        // A code fence around all of them closes after the last text.
        let fences = answer[..<first.range.lowerBound]
            .components(separatedBy: "```").count - 1
        let fence = fences.isMultiple(of: 2) ? nil : answer.range(
            of: "\n```", options: [.backwards, .literal],
            range: last.range.upperBound..<answer.endIndex
        )
        let ends = labels.dropFirst().map(\.range.lowerBound)
            + [fence?.lowerBound ?? answer.endIndex]
        var texts = zip(labels, ends).map { label, end in
            String(answer[label.range.upperBound..<end])
        }
        // Nobody can see whether the last text is complete.
        if isCutOff { texts[texts.count - 1] = "" }
        texts = cleaner.withoutDecoration(texts)
        return Dictionary(zip(labels.map(\.name), texts)) {
            $0 == $1 ? $0 : ""
        }
    }
}

// MARK: - Regular expressions

private extension LooseVariantsReader {
    /// Throws when the search has stopped early. That must not look like a text
    /// without a match.
    static func matches(
        of pattern: String,
        in text: String
    ) throws -> [NSTextCheckingResult] {
        var matches: [NSTextCheckingResult] = []
        var hasFailed = false
        try NSRegularExpression(pattern: pattern).enumerateMatches(
            in: text, options: .reportCompletion,
            range: NSRange(text.startIndex..., in: text)
        ) { match, flags, _ in
            if let match { matches.append(match) }
            if flags.contains(.internalError) { hasFailed = true }
        }
        if hasFailed { throw CocoaError(.formatting) }
        return matches
    }

    /// The first group of a pattern with `name`.
    static func name(
        in match: NSTextCheckingResult,
        of text: String
    ) -> VariantName? {
        Range(match.range(at: 1), in: text).flatMap {
            VariantName(rawValue: text[$0].lowercased())
        }
    }
}
