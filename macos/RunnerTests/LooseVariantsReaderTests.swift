import XCTest
@testable import Make_It_Sound_Natural

/// `ChatCompletionsFormatTests` has the ordinary loose answers. Here the
/// selected text decides, or the form can only be refused.
final class LooseVariantsReaderTests: XCTestCase {
    // MARK: - The text of the user looks like the form

    func testTheTextOfTheUserIsNotTakenForTheForm() {
        for text in [
            #"Our config is {"formal": "Dear Sir"} and it works."#,
            "The page has ---FORMAL--- as a divider.",
            #"Send {"tone": "formal"} to the endpoint."#,
            #"Set {"style": "formal"} in the config, please."#,
            "The keys are {balanced: 1, casual: 2}.",
            #"{"port": 80} is the default config, please keep it."#,
            #"["id", "name"] should be the columns"#,
            #"{"formal": "Dear Sir"}"#,
            "[1, 2, 3]",
            "Use this:\n```json\n{\"port\": 80}\n```",
            "```swift\nlet a = 1\n```",
            "We use <think> tags.\nAnd </think>\nto close them.",
            "<think> and </think> mark the thoughts.",
            "The last tag is </think>\nand the first one opens it.",
            "1. balanced: b\n2. casual: c",
            "1. balanced: b\n2. casual: c\n3. formal: f\n4. concise: n"
        ] {
            XCTAssertEqual(read(text, rewriting: text), text)
        }
    }

    func testAMarkerInsideOfALineIsNoLabel() {
        let text = "The page has ---FORMAL--- as a divider."

        XCTAssertEqual(read(text), text)
        for variant in ["Balanced", "Formal"] {
            XCTAssertEqual(
                LLMService().pasteableVariant(from: text, variant: variant),
                text
            )
        }
    }

    func testPlainTextsThatOnlyResembleTheForm() {
        for answer in [
            "We use <think> tags.\nAnd </think>\nto close them.",
            "1. Balanced meals are important\n2. Sleep well",
            "Balanced: b\nCasual: c\nFormal: f\nFormal: g"
        ] {
            XCTAssertEqual(read(answer), answer)
        }
    }

    // MARK: - JSON

    func testJsonInsideOfTheTextsAfterMarkerLinesStays() {
        for json in [
            #"{"formal": "yes"}"#, #"{"formal": "yes", "casual": "no"}"#
        ] {
            XCTAssertEqual(
                read(
                    "---BALANCED---\nSet \(json) now\n---CASUAL---\nc\n" +
                        "---FORMAL---\nf\n---CONCISE---\nn"
                ),
                marked("Set \(json) now", "c", "f", "n")
            )
        }
    }

    func testAKeyOfSeveralWordsEndsTheTextBeforeIt() {
        for key in ["word count", "word-count"] {
            XCTAssertEqual(
                read(#"{"balanced":"b","formal":"f","\#(key)":"5"}"#),
                marked("b", "", "f", "")
            )
        }
    }

    func testJsonThatTheModelHasMadeUpIsRefused() {
        for answer in [
            "Sure! Here is the rewrite:\n{\"text\":\"b\"}",
            #"Sure: {\"language\":\"en\",\"balanced\":\"b\"}"#,
            #"Sure: {\"text\":\"b\"}"#,
            #"Sure: {"formal":"Dear Sir"} Enjoy!"#,
            "[1,2,3]", "[null]", "[[1,2],[3,4]]"
        ] {
            XCTAssertEqual(read(answer), unexpected, answer)
        }
    }

    /// The keys are the ones of the form, although the user writes JSON too.
    func testTheFormIsRefusedForASelectionWithBrackets() {
        for answer in [
            #"{"balanced":{"text":"b"},"casual":{"text":"c"}}"#,
            #"[{"style":"balanced","text":"{b}"}, {}]"#,
            #"Sure: {\"language\":\"en\",\"balanced\":\"b\"}"#,
            "{balanced: 1, casual: 2}",
            "[[[["
        ] {
            XCTAssertEqual(
                read(answer, rewriting: "Hi {name}"), unexpected, answer
            )
        }
    }

    /// The search gives up on such an answer. That is no proof of plain text.
    func testAnAnswerThatCannotBeCheckedIsRefused() {
        let answer = "{" + String(repeating: "\n", count: 1_100_000)

        XCTAssertEqual(read(answer), unexpected)
    }

    // MARK: - Lists

    func testAListThatCannotBeReadIsRefused() {
        let labels = [
            "1. **NAME** - b", "1. **NAME** (best rewrite): b", "• NAME: b",
            "1. \"NAME\": b", "--- NAME ---\nb", "<NAME>b</NAME>"
        ]
        let lists = labels.map { label in
            VariantName.allCases.map {
                label.replacingOccurrences(of: "NAME", with: $0.rawValue)
            }.joined(separator: "\n")
        }
        for answer in lists + [
            "1. balanced: b\n2. casual: c\n3. formal: f",
            "1. **Balanced**\nb",
            "1. balanced: b\nFormal: x\n2. casual: c\n3. formal: f\n" +
                "4. concise: n"
        ] {
            XCTAssertEqual(read(answer), unexpected, answer)
        }
    }

    // MARK: - What stands around the texts

    func testWhatTheModelPutsAroundTheTextsIsRemoved() {
        let four = marked("b", "c", "f", "n")

        for answer in [
            "### Balanced\nb\n\n---\n\n### Casual\nc\n\n---\n\n" +
                "### Formal\nf\n\n---\n\n### Concise\nn",
            "1. balanced: \"b\"\n2. casual: \"c\"\n3. formal: \"f\"\n" +
                "4. concise: \"n\"",
            "Balanced: “b”\nCasual: “c”\nFormal: “f”\nConcise: “n”",
            "### Balanced\n> b\n### Casual\n> c\n### Formal\n> f\n" +
                "### Concise\n> n",
            "**---BALANCED---**\nb\n**---CASUAL---**\nc\n" +
                "**---FORMAL---**\nf\n**---CONCISE---**\nn",
            "# ---BALANCED---\nb\n# ---CASUAL---\nc\n" +
                "# ---FORMAL---\nf\n# ---CONCISE---\nn"
        ] {
            XCTAssertEqual(read(answer), four, answer)
        }
        XCTAssertEqual(
            read(
                "1. balanced: Hi Ann,\n\n   See you.\n     - Bo\n" +
                    "2. casual: c\n3. formal: f\n4. concise: n"
            ),
            marked("Hi Ann,\n\nSee you.\n  - Bo", "c", "f", "n")
        )
    }

    func testWhatOnlySomeTextsHaveStays() {
        XCTAssertEqual(
            read(
                "### Balanced\n\"b\"\n### Casual\n> c\n### Formal\n" +
                    "\"f\" and \"g\"\n### Concise\nn\n---"
            ),
            marked("\"b\"", "> c", "\"f\" and \"g\"", "n\n---")
        )
        // These quotes do not stand around the text.
        let text = "\"a\" or \"b\""
        let answer = VariantName.allCases
            .map { "\($0.marker)\n\(text)" }.joined(separator: "\n")
        XCTAssertEqual(read(answer), marked(text, text, text, text))
    }

    func testWhatTheSelectedTextHasStaysAroundTheTexts() {
        for text in [
            "\"b\"", "> b", "```\nb\n```", "b\n---", "b\n    c"
        ] {
            let answer = VariantName.allCases
                .map { "\($0.marker)\(text)" }.joined(separator: "\n")

            XCTAssertEqual(
                read(answer, rewriting: text), marked(text, text, text, text)
            )
        }
    }

    func testACodeBlockBeforeTheLabelsIsNoFenceAroundThem() {
        XCTAssertEqual(
            read(
                "I ran:\n```\nx\n```\n---BALANCED---\nb\n---CASUAL---\nc\n" +
                    "---FORMAL---\nf\n---CONCISE---\nRun\n```\nls\n```"
            ),
            marked("b", "c", "f", "Run\n```\nls\n```")
        )
    }

    func testThoughtsAreRemovedBeforeTheFence() {
        for answer in [
            "<think>Easy.</think>\n```\nHi\n```", "\n<think>Easy.</think> Hi"
        ] {
            XCTAssertEqual(read(answer), "Hi", answer)
        }
        // The user writes about the tags, and the model still thinks.
        XCTAssertEqual(
            read("<think>Easy.</think>\n\nHi", rewriting: "Use <think>"), "Hi"
        )
    }

    // MARK: - An answer that has reached the token limit

    func testOnlyCompleteTextsOfACutOffAnswerAreUsed() {
        for (answer, expected) in [
            (#"{"balanced":"b","casual":"c","formal":"f","concise":"n"}"#,
             marked("b", "c", "f", "n")),
            (#"{"balanced":"b","casual":"c and th"#, marked("b", "", "", "")),
            ("---BALANCED---\nb\n---CASUAL---\nc and th",
             marked("b", "", "", "")),
            ("1. balanced: b\n2. casual: c\n3. formal: f\n4. concise: n an",
             marked("b", "c", "f", ""))
        ] {
            XCTAssertEqual(read(answer, isCutOff: true), expected, answer)
        }
        for answer in [
            "Hello, the meeting is mo", "", #"{"balanced":"Hel"#,
            "---BALANCED---\nPlease send the report by Fri",
            "1. balanced: b\n2. cas"
        ] {
            XCTAssertEqual(
                read(answer, isCutOff: true),
                "The response was cut off before it finished.", answer
            )
        }
    }

    // MARK: - Helpers

    private let unexpected = "The model returned an unexpected answer."

    /// What the app would use, or the message that it would show.
    private func read(
        _ answer: String,
        rewriting selectedText: String = "Some text",
        isCutOff: Bool = false
    ) -> String {
        let reader = LooseVariantsReader(
            selectedText: selectedText, isCutOff: isCutOff
        )
        switch reader.content(of: answer) {
        case .success(let content): return content
        case .failure(let failure): return failure.message
        }
    }

    private func marked(_ texts: String...) -> String {
        zip(VariantName.allCases, texts)
            .map { "\($0.marker)\n\($1)" }.joined(separator: "\n\n")
    }
}
