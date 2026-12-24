import XCTest
@testable import Make_It_Sound_Natural

final class CorrectionVariantsJSONTests: XCTestCase {
    func testMarkerContentListsVariantsInMarkerOrder() throws {
        let json = """
        {"concise":"n","formal":"f","casual":"c","balanced":"b"}
        """

        let variants = try JSONDecoder().decode(
            CorrectionVariantsJSON.self,
            from: Data(json.utf8)
        )

        XCTAssertEqual(
            variants.markerContent,
            "---BALANCED---\nb\n\n---CASUAL---\nc\n\n" +
            "---FORMAL---\nf\n\n---CONCISE---\nn"
        )
    }

    /// Nothing cuts a text at a marker in small letters.
    func testOnlyMarkersInCapitalsAreRemovedFromTheTexts() throws {
        let menu = "Dress code\n---Casual---\nJeans\n---Formal---\nSuit"

        XCTAssertEqual(
            try VariantName.allCases.map { try pasted($0, menu) },
            [menu, menu, menu, menu]
        )
        XCTAssertEqual(
            try VariantName.allCases.map {
                try pasted($0, "a ---FORMAL--- b\n---CASUAL---\nc")
            },
            ["a  b\n\nc", "c", "a  b\n\nc", "a  b\n\nc"]
        )
    }

    /// The text that the app pastes when the model writes `text` four times.
    private func pasted(_ name: VariantName, _ text: String) throws -> String? {
        let json = try JSONEncoder().encode(Dictionary(
            uniqueKeysWithValues: VariantName.allCases.map {
                ($0.rawValue, text)
            }
        ))
        let variants = try JSONDecoder().decode(
            CorrectionVariantsJSON.self, from: json
        )
        return LLMService().pasteableVariant(
            from: variants.markerContent, variant: name.rawValue.capitalized
        )
    }

    func testDecodingFailsWhenAKeyIsMissing() {
        let json = """
        {"balanced":"b","casual":"c","formal":"f"}
        """

        XCTAssertThrowsError(
            try JSONDecoder().decode(
                CorrectionVariantsJSON.self,
                from: Data(json.utf8)
            )
        )
    }

    func testBlankSelectedVariantIsNotPasteable() throws {
        let json = """
        {"balanced":"  ","casual":"c","formal":"f","concise":"n"}
        """
        let content = try JSONDecoder().decode(
            CorrectionVariantsJSON.self,
            from: Data(json.utf8)
        ).markerContent
        let service = LLMService()

        XCTAssertNil(service.pasteableVariant(from: content, variant: "Balanced"))
        XCTAssertEqual(
            service.pasteableVariant(from: content, variant: "Casual"),
            "c"
        )
    }
}
