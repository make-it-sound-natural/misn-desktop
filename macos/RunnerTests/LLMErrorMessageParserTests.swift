import XCTest
@testable import Make_It_Sound_Natural

final class LLMErrorMessageParserTests: XCTestCase {

    func testNilOrEmptyBodyReturnsHttpStatus() {
        XCTAssertEqual(
            LLMErrorMessageParser.errorInfo(from: nil, statusCode: 402).message,
            "HTTP Error: 402"
        )
        XCTAssertEqual(
            LLMErrorMessageParser.errorInfo(from: Data(), statusCode: 500).message,
            "HTTP Error: 500"
        )
    }

    func testOpenRouterStyleNestedMessageAndNumericCode() {
        let json = """
        {"error":{"message":"Need more credits","code":402,"metadata":{}}}
        """
        let data = Data(json.utf8)
        let msg = LLMErrorMessageParser.errorInfo(from: data, statusCode: 402).message
        XCTAssertTrue(msg.contains("credits"), "Expected provider message: \(msg)")
    }

    func testNumeric402WhenMessageEmptyUsesMappedString() {
        let json = #"{"error":{"code":402,"message":""}}"#
        let data = Data(json.utf8)
        let msg = LLMErrorMessageParser.errorInfo(from: data, statusCode: 402).message
        XCTAssertEqual(
            msg,
            "Insufficient credits or quota. Check your provider account."
        )
    }

    func testOpenAIStringCodes() {
        let json = #"{"error":{"code":"invalid_api_key"}}"#
        let data = Data(json.utf8)
        let msg = LLMErrorMessageParser.errorInfo(from: data, statusCode: 401).message
        XCTAssertEqual(msg, "Invalid API key. Check settings.")
    }

    func testInvalidApiKeyIsAuthenticationFailure() {
        let json = #"{"error":{"code":"invalid_api_key"}}"#
        let data = json.data(using: .utf8)

        let parsed = LLMErrorMessageParser.errorInfo(
            from: data,
            statusCode: 401
        )

        XCTAssertEqual(parsed.message, "Invalid API key. Check settings.")
        XCTAssertTrue(parsed.isAuthenticationFailure)
    }

    func testQuotaErrorIsNotAuthenticationFailure() {
        let json = #"{"error":{"code":402}}"#
        let data = json.data(using: .utf8)

        let parsed = LLMErrorMessageParser.errorInfo(
            from: data,
            statusCode: 402
        )

        XCTAssertFalse(parsed.isAuthenticationFailure)
    }

    func testTopLevelErrorString() {
        let json = #"{"error":"Simple provider error"}"#
        let data = Data(json.utf8)
        let msg = LLMErrorMessageParser.errorInfo(from: data, statusCode: 400).message
        XCTAssertEqual(msg, "Simple provider error")
    }

    func testTruncationLongMessage() {
        let long = String(repeating: "a", count: 250)
        let json = #"{"error":{"message":"\#(long)"}}"#
        let data = Data(json.utf8)
        let msg = LLMErrorMessageParser.errorInfo(from: data, statusCode: 400).message
        XCTAssertEqual(msg.count, LLMErrorMessageParser.maxUserErrorLength)
        XCTAssertTrue(msg.hasSuffix("…"))
    }

    func testProviderUnsupportedImageMessageSurfaces() {
        let json = """
        {
          "error": {
            "message": "Model does not support image input",
            "code": 400
          }
        }
        """
        let data = Data(json.utf8)

        let msg = LLMErrorMessageParser.errorInfo(
            from: data,
            statusCode: 400
        ).message

        XCTAssertEqual(msg, "Model does not support image input")
    }

    func testTokenGuardImagePayloadErrorSurfacesProviderMessage() {
        let json = """
        {"error":{"message":"Failed to deserialize the JSON body into the target type: messages[1]: unknown variant image_url, expected text","type":"invalid_request_error"}}
        """

        let msg = LLMErrorMessageParser.errorInfo(
            from: Data(json.utf8),
            statusCode: 400
        ).message

        XCTAssertTrue(msg.contains("unknown variant image_url"))
    }

    func testLongProviderMessageIsCutForDisplayAndKeptWholeForTheRecord() {
        let limit = LLMErrorMessageParser.maxUserErrorLength
        let text = String(repeating: "a", count: limit + 50)
        let data = Data(#"{"error":{"message":"\#(text)"}}"#.utf8)

        let parsed = LLMErrorMessageParser.errorInfo(
            from: data, statusCode: 400
        )

        XCTAssertEqual(parsed.message, String(text.prefix(limit - 1)) + "…")
        XCTAssertEqual(parsed.fullMessage, text)
    }

    func testInvalidJsonFallsBackToHttp() {
        let data = Data("{not-json".utf8)
        XCTAssertEqual(
            LLMErrorMessageParser.errorInfo(from: data, statusCode: 503).message,
            "HTTP Error: 503"
        )
    }
}
