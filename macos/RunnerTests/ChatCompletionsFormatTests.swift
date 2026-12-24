import XCTest
@testable import Make_It_Sound_Natural

final class ChatCompletionsFormatTests: XCTestCase {
    private let format = ChatCompletionsFormat(provider: "openrouter")

    func testStructuredOutputBecomesMarkerContent() throws {
        let variants = """
        {"balanced":"b","casual":"c","formal":"f","concise":"n"}
        """
        let body = try JSONSerialization.data(withJSONObject: [
            "choices": [["message": ["content": variants]]]
        ])

        let result = format.variantsContent(from: body)

        XCTAssertEqual(
            try result.get(),
            "---BALANCED---\nb\n\n---CASUAL---\nc\n\n" +
            "---FORMAL---\nf\n\n---CONCISE---\nn"
        )
    }

    /// Not every provider keeps the model to the schema.
    func testReadsTheVariantsFromALooseAnswer() throws {
        let object = #"{"balanced":"Hi {name}","casual":"Hey","# +
            #""formal":"Dear \"all\"","concise":"Hi"}"#
        let note = object.dropLast() + #","note":{"formal":"polite"}}"#
        let all = marked("Hi {name}", "Hey", "Dear \"all\"", "Hi")

        try checkReading([
            ("a code fence", "```json\n\(object)\n```", all),
            ("words around", "Here:\n```\n\(object)\n```\nI kept {name}.", all),
            ("words about it", "\(object)\n\"formal\": \"Dear\" is kept.", all),
            ("a note in the object", "Here:\n\(note)", all),
            ("the same again", "\(object)\n\(object)", all),
            (
                "a draft of one variant before",
                "{\"formal\":\"A\"} Better:\n\(object)",
                marked("Hi {name}", "Hey", "", "Hi")
            ),
            (
                "thoughts before a cut",
                "<think>\(object)</think>{\"balanced\":\"b\",\"casual",
                marked("b", "", "", "")
            ),
            ("names in capitals", object.replacingOccurrences(
                of: "balanced", with: "Balanced"
            ), all),
            (
                "one variant missing",
                #"{"balanced":"b","formal":"f","concise":"n"}"#,
                marked("b", "", "f", "n")
            ),
            (
                "variants that are no text",
                #"{"balanced":"b","casual":null,"formal":["f"],"concise":"n"}"#,
                marked("b", "", "", "n")
            ),
            (
                "marker lines in the texts",
                #"{"balanced":"---BALANCED---\nb\n---CASUAL---\nx","casual":"# +
                    #""---CASUAL---\nc","formal":"a ---FORMAL--- f"}"#,
                marked("b", "c", "a  f", "")
            )
        ])
    }

    func testReadsTheVariantsFromABrokenObject() throws {
        let two = marked("b", "c", "", "")

        try checkReading([
            ("no braces", #""balanced":"b","casual":"c""#, two),
            ("a comma too many", #"{"balanced":"b","casual":"c",}"#, two),
            ("cut off at a comma", #"{"balanced":"b","casual":"c","#, two),
            (
                "cut off in the second variant",
                #"{"balanced":"b \"1\": 2","casual":"c and th"#,
                marked("b \"1\": 2", "", "", "")
            ),
            (
                "beside the code fence",
                "```json {\"balanced\":\"b\",\n\"casual\":\"c\"}\n```", two
            ),
            (
                "quotes that are not escaped",
                #"{"balanced":"Say "hi", then go","casual":"c","formal":"f"}"#,
                marked("", "c", "f", "")
            ),
            (
                "such quotes around signs of the JSON",
                #"{"balanced":"a ", " or ": " b","casual":"a "}" b","# +
                    #""formal":"f"}"#,
                marked("", "", "f", "")
            ),
            (
                "a broken variant after a draft",
                #"{"balanced":"A"} {"balanced":"Say "hi"","casual":"c"}"#,
                marked("", "c", "", "")
            ),
            (
                "escaped apostrophes",
                #"{"balanced":"I\'m \"in\"","casual":"C:\\'s","formal":"f"}"#,
                marked("I'm \"in\"", "C:\\'s", "f", "")
            ),
            (
                "line breaks as they are",
                "{\"balanced\":\n\"one\n\ttwo\r\nthree\",\"casual\":\"c\"}",
                marked("one\n\ttwo\r\nthree", "c", "", "")
            )
        ])
    }

    func testReadsTheVariantsAfterMarkerLines() throws {
        try checkReading([
            (
                "some missing",
                "---BALANCED---\nb\n\n---CONCISE---\nn",
                marked("b", "", "", "n")
            ),
            (
                "another order",
                "Sure!\n---CONCISE---\nn\n---FORMAL---\nf\n---BALANCED---\nb",
                marked("b", "", "f", "n")
            ),
            (
                "one variant twice, and another one the same twice",
                "---BALANCED---\nA\n---BALANCED---\nb\n" +
                    "---CASUAL---\nc\n---CASUAL---\nc",
                marked("", "c", "", "")
            ),
            (
                "in a code fence",
                "```\n---BALANCED---\nb\n---CASUAL---\nuse `c`\r\n```\nDone.",
                marked("b", "use `c`", "", "")
            ),
            (
                "each text in a code fence",
                "---BALANCED---\n```\nb\n```\n---CASUAL---\n```\nc\n```",
                marked("b", "c", "", "")
            ),
            (
                "a text with a code fence",
                "```\n---BALANCED---\nb\n---CASUAL---\nRun\n```\nls\n```\n```",
                marked("b", "Run\n```\nls\n```", "", "")
            )
        ])
    }

    /// The prompt describes the variants as a list, and a model that has not
    /// seen the schema answers with one.
    func testReadsTheVariantsFromAList() throws {
        let four = marked("b", "c", "f", "n")

        try checkReading([
            (
                "numbers",
                "1. balanced: b\n2. casual: c\n3. formal: f\n4. concise: n",
                four
            ),
            (
                "names as code",
                "- `balanced`: b\n- `casual`: c\n- `formal`: f\n- `concise`: n",
                four
            ),
            (
                "bold names and words around",
                "Sure!\n\n- **Balanced:** b\n- **Casual**: c\n" +
                    "- **Formal:** f\n- **Concise**: n", four
            ),
            (
                "headings",
                "### Balanced\nb\n### Casual\nc\n### Formal\nf\n### Concise\nn",
                four
            ),
            (
                "names and more lines in the texts",
                "Balanced: Formal: b\n\n2. b\nCasual: c\nFormal: f\nConcise: n",
                marked("Formal: b\n\n2. b", "c", "f", "n")
            )
        ])
    }

    func testAVariantThatTheModelLeavesOutIsNotPasted() throws {
        let content = try read(#"{"balanced":"b","concise":"n"}"#).get()
        let service = LLMService()

        XCTAssertEqual(
            ["Balanced", "Casual", "Formal", "Concise"].map {
                service.pasteableVariant(from: content, variant: $0)
            },
            ["b", nil, nil, "n"]
        )
    }

    func testABrokenAnswerNeverGetsIntoTheText() {
        let bareNames = "{\n  balanced: \"b\",\n  casual: \"c\",\n" +
            "  formal: \"f\",\n  concise: \"n\"\n}"

        for answer in [
            bareNames,
            #"{"balanced":"b"} User: Hi! Assistant: {"balanced":"Hi!"}"#,
            #"{"balanced":"Hello th"#,
            #"{"bal"#,
            #"{"balanced":{"text":"b"},"casual":{"text":"c"}}"#,
            "Here you go: {'balanced': 'b', 'casual': 'c'}",
            "Here you go: {“balanced”: “b”, “casual”: “c”}",
            #""{\"balanced\":\"b\",\"casual\":\"c\"}""#,
            #"{"variants":["b","c","f","n"]}"#,
            #"["b","c","f","n"]"#,
            #"Sure: [{"style":"balanced","text":"b"}]"#,
            #"Sure: {"language":"en","balanced":{"text":"b"}}"#,
            #""{\"text\":\"b\"}""#,
            "{'text': 'b'}",
            "```json\n{\"text\":\"b\"}\n```",
            #"{\"text\":\"b\"}"#,
            #"Sure: {\"balanced\":\"b\"}"#,
            #"Sure: [{\"style\":\"balanced\"}]"#,
            "Sure: [{'style': 'balanced', 'text': 'b'}]",
            #"[{"text":"b"#,
            "```json\n{\"text\":\"b",
            "[]", "{", "```json"
        ] {
            XCTAssertEqual(
                failureMessage(read(answer)),
                "The model returned an unexpected answer.",
                answer
            )
        }
    }

    /// The session reads an answer on a thread with a small stack.
    func testAnAnswerThatOnlyOpensBracketsFails() {
        let queue = OperationQueue()
        for (bracket, count) in [("{\"balanced\":", 3_000), ("[", 513)] {
            queue.addOperation { [self] in
                XCTAssertEqual(
                    failureMessage(
                        read(String(repeating: bracket, count: count))
                    ),
                    "The model returned an unexpected answer.",
                    bracket
                )
            }
        }
        queue.waitUntilAllOperationsAreFinished()
    }

    /// Trying every shorter piece as well would take minutes.
    func testALongBrokenAnswerIsReadAtOnce() {
        let start = Date()

        for answer in [
            "{\"balanced\":\"b\"" + String(repeating: " ", count: 60_000) + "x",
            "{\"balanced\":\"" + String(repeating: "a", count: 60_000),
            String(repeating: " ", count: 60_000) + "x"
        ] {
            _ = read(answer)
        }

        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }

    func testAnAnswerWithoutAnyTextFails() {
        for answer in [
            #"{"balanced":"","casual":" ","formal":"\n","concise":""}"#,
            #"{"balanced":"","casual":""}"#,
            "---BALANCED---\n\n---CASUAL---\n",
            "<think>{\"balanced\":\"b\",\"casual\":\"c\"} Or",
            "", " \n"
        ] {
            XCTAssertEqual(
                failureMessage(read(answer)),
                "The model returned an empty rewrite.",
                answer
            )
        }
    }

    /// The model has only written the new text, which can hold anything.
    func testAnAnswerWithoutTheFormIsTheNewText() throws {
        for answer in [
            "Rewritten text",
            "[Draft] Hi {name}, is \"formal\" right?",
            "{{name}}, [[here]] you go",
            "[[here]] you go",
            "[ ] Buy milk",
            "```npm install\nnpm test```",
            "Pick a tone: \"formal\", \"casual\"",
            "It is \"formal\": no contractions. Set \"tone\": \"formal\".",
            "Use {formal}: it is polite.",
            "```\nHi\n```\nBye",
            "Put </think> at the end.\nBye",
            "Balanced: b\nCasual: c\nFormal: f",
            "Balanced: b\nCasual: c\nFormal: f\nConcise: n\nFormal: g"
        ] {
            XCTAssertEqual(try read(answer).get(), answer)
        }
        XCTAssertEqual(try read("\n```\nHi\n\nBye\n```\n").get(), "Hi\n\nBye")
        XCTAssertEqual(try read("<think>Easy.</think>\nHi").get(), "Hi")
        XCTAssertEqual(try read("Easy.\n</think>\n\nHi").get(), "Hi")
    }

    func testTheSelectedTextAndTheTokenLimitDecideAboutAnAnswer() throws {
        let answer = #"Use {"port": 80}"#
        let complete = try body(answer)
        let cutOff = try body(answer, finishReason: "length")

        XCTAssertEqual(
            try format.variantsContent(from: complete, rewriting: "{}").get(),
            answer
        )
        XCTAssertEqual(
            failureMessage(
                format.variantsContent(from: complete, rewriting: "Port 80")
            ),
            "The model returned an unexpected answer."
        )
        XCTAssertEqual(
            failureMessage(
                format.variantsContent(from: cutOff, rewriting: "{}")
            ),
            "The response was cut off before it finished."
        )
    }

    /// A provider can ignore `response_format`, and the prompt itself asks for
    /// a list.
    func testEveryRequestAsksForTheJsonObject() {
        for provider in ["openrouter", "tokenguard"] {
            let instructions = ChatCompletionsFormat(provider: provider)
                .sentInstructions("Rewrite naturally.")

            XCTAssertTrue(instructions.hasPrefix("Rewrite naturally."))
            XCTAssertTrue(instructions.contains(
                "exactly these string keys: balanced, casual, formal, concise."
            ))
        }
    }

    func testNonJsonBodyFailsWithJsonParsingError() {
        let result = format.variantsContent(from: Data("not JSON".utf8))

        XCTAssertEqual(failureMessage(result), "JSON parsing error")
    }

    func testNonObjectBodyFailsWithInvalidStructure() {
        let result = format.variantsContent(from: Data("[]".utf8))

        XCTAssertEqual(failureMessage(result), "Invalid JSON structure")
    }

    func testPayloadNeverSendsServiceTier() {
        for provider in ["openai", "openrouter", "tokenguard"] {
            for speed in [RequestSpeed.fast, .ultrafast] {
                let config = LLMService.Configuration(
                    provider: provider,
                    apiKey: "openai-key",
                    openRouterApiKey: "router-key",
                    customProviderApiKey: "custom-key",
                    customProviderBaseUrl: "https://example.com/v1",
                    model: "test-model",
                    customPrompt: nil,
                    context: nil,
                    targetProfileInstruction: nil,
                    screenshotAttachment: nil,
                    accessibilityContext: nil,
                    requestSpeed: speed
                )
                let body = ChatCompletionsFormat(provider: provider).payload(
                    text: "Selected text",
                    config: config,
                    systemInstructions: "Rewrite naturally."
                )

                XCTAssertNil(body["service_tier"], "\(provider), \(speed)")
            }
        }
    }

    private func read(_ answer: String) -> Result<String, LLMResponseFailure> {
        format.variantsContent(from: (try? body(answer)) ?? Data())
    }

    private func body(
        _ answer: String,
        finishReason: String = "stop"
    ) throws -> Data {
        try JSONSerialization.data(withJSONObject: ["choices": [[
            "message": ["content": answer], "finish_reason": finishReason
        ]]])
    }

    private func checkReading(
        _ cases: [(name: String, answer: String, expected: String)]
    ) throws {
        for (name, answer, expected) in cases {
            XCTAssertEqual(try read(answer).get(), expected, name)
        }
    }

    private func marked(
        _ balanced: String,
        _ casual: String,
        _ formal: String,
        _ concise: String
    ) -> String {
        "---BALANCED---\n\(balanced)\n\n---CASUAL---\n\(casual)\n\n" +
            "---FORMAL---\n\(formal)\n\n---CONCISE---\n\(concise)"
    }

    private func failureMessage(
        _ result: Result<String, LLMResponseFailure>
    ) -> String? {
        guard case .failure(let failure) = result else { return nil }
        return failure.message
    }
}
