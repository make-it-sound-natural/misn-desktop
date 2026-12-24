import Foundation

/// Finds the text of the model in a Chat Completions response.
struct LLMResponseParser {
    private static let appLog = AppLog(category: "LLMResponseParser")

    /// The text that the model has written, or nil. `LooseVariantsReader` finds
    /// the variants in it.
    /// - Parameter json: The JSON dictionary from the API response
    static func parse(_ json: [String: Any]) -> String? {
        appLog.log("Response keys: \(json.keys.joined(separator: ", "))")

        guard let message = firstChoice(json)?["message"] as? [String: Any],
              let text = message["content"] as? String else {
            logParsingFailure(json)
            return nil
        }
        return text
    }

    /// Whether the answer has reached the token limit.
    static func isCutOff(_ json: [String: Any]) -> Bool {
        firstChoice(json)?["finish_reason"] as? String == "length"
    }

    private static func firstChoice(_ json: [String: Any]) -> [String: Any]? {
        (json["choices"] as? [[String: Any]])?.first
    }

    // MARK: - Logging

    private static func logParsingFailure(_ json: [String: Any]) {
        appLog.log("❌ All parsing strategies failed! Dumping structure:")

        if let outputVal = json["output"] {
            appLog.log("Debug: 'output' field type: \(type(of: outputVal))")
            if let outputArr = outputVal as? [[String: Any]] {
                appLog.log(
                    "Debug: 'output' is array with \(outputArr.count) elements"
                )
                for (index, item) in outputArr.enumerated() {
                    let path = "Debug: output[\(index)]"
                    let keys = item.keys.joined(separator: ", ")
                    appLog.log("\(path) keys: \(keys)")
                    if let type = item["type"] as? String {
                        appLog.log("\(path).type length: \(type.count)")
                    }
                    if let summary = item["summary"] as? String {
                        appLog.log("\(path).summary length: \(summary.count)")
                    } else {
                        appLog.log("\(path).summary: NIL")
                    }

                    if let contentList = item["content"] as? [[String: Any]] {
                        appLog.log(
                            "\(path).content has " +
                            "\(contentList.count) elements"
                        )
                        if let firstContent = contentList.first {
                            let keys = firstContent.keys.joined(separator: ", ")
                            appLog.log("\(path).content[0] keys: \(keys)")
                        }
                    }
                }
            } else {
                appLog.log("Debug: 'output' is not [[String: Any]]")
            }
        } else {
            appLog.log("Debug: 'output' field is missing")
        }

        if let textVal = json["text"] {
            appLog.log("Debug: 'text' field type: \(type(of: textVal))")
            if let textDict = textVal as? [String: Any] {
                appLog.log(
                    "Debug: 'text' keys: " +
                    textDict.keys.joined(separator: ", ")
                )
            }
        }
    }
}
