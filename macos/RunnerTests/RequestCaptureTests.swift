import XCTest
@testable import Make_It_Sound_Natural

/// Verifies the capture data that appears in a request record.
final class RequestCaptureTests: XCTestCase {
    func testUsableRunEncodesItsDetailsAndTheSentBlock() throws {
        let context = usableContext()

        let entry = try encode(.usable(context), screenshotMode: .off)

        XCTAssertEqual(entry["app"] as? String, "Slack")
        XCTAssertEqual(
            entry["bundleId"] as? String,
            "com.tinyspeck.slackmacgap"
        )
        XCTAssertEqual(entry["role"] as? String, "AXTextArea")
        XCTAssertEqual(entry["subrole"] as? String, "AXContentList")
        XCTAssertEqual(entry["mode"] as? String, "fieldAndNearby")
        XCTAssertEqual(entry["usable"] as? Bool, true)
        XCTAssertNil(entry["unusableReason"])
        XCTAssertEqual(
            entry["timingsMs"] as? [String: Double],
            [
                "focusedElement": 1.5,
                "metadata": 2.5,
                "excerpt": 3.5,
                "nearby": 4.5,
                "total": 12.5
            ]
        )
        let nearby = try XCTUnwrap(entry["nearby"] as? [String: Any])
        XCTAssertEqual(nearby["textLength"] as? Int, 25)
        XCTAssertEqual(nearby["nodesVisited"] as? Int, 12)
        XCTAssertNil(nearby["cutoff"])
        XCTAssertEqual(entry["requestedManualAccessibility"] as? Bool, false)
        let screenshot = try XCTUnwrap(entry["screenshot"] as? [String: Any])
        XCTAssertEqual(screenshot["taken"] as? Bool, false)
        XCTAssertEqual(screenshot["reason"] as? String, "screenshotOff")
        let parts = try XCTUnwrap(entry["parts"] as? [String: String])
        XCTAssertEqual(parts["windowTitle"], "#design - AdGuard")
        XCTAssertEqual(parts["fieldLabel"], "Message #design")
        XCTAssertEqual(parts["textBeforeSelection"], "Hi team, ")
        XCTAssertEqual(parts["textAfterSelection"], " Thanks!")
        XCTAssertEqual(parts["nearbyText"], "Anna: is the draft ready?")
        let block = try XCTUnwrap(PromptTemplates.appContextSection(context))
        XCTAssertEqual(entry["appContext"] as? String, block)
    }

    func testUnusableRunEncodesTheReasonAndNoBlock() throws {
        var partial = AccessibilityContext(
            mode: .field,
            appName: "Visual Studio Code",
            bundleId: "com.microsoft.VSCode"
        )
        partial.role = "AXWindow"
        partial.requestedManualAccessibility = true

        let entry = try encode(
            .unusable(.windowOrApplicationRole, partial: partial),
            screenshotMode: .activeApplication
        )

        XCTAssertEqual(entry["usable"] as? Bool, false)
        XCTAssertEqual(
            entry["unusableReason"] as? String, "windowOrApplicationRole"
        )
        XCTAssertEqual(entry["mode"] as? String, "field")
        XCTAssertEqual(entry["role"] as? String, "AXWindow")
        XCTAssertNil(entry["subrole"])
        XCTAssertNil(entry["appContext"])
        XCTAssertNil(entry["nearby"])
        XCTAssertEqual(entry["requestedManualAccessibility"] as? Bool, true)
        let screenshot = try XCTUnwrap(entry["screenshot"] as? [String: Any])
        XCTAssertEqual(screenshot["taken"] as? Bool, true)
        XCTAssertEqual(screenshot["reason"] as? String, "accessibilityUnusable")
    }

    /// A selection that fills the field can still carry its app and label.
    func testUnusableRunThatKeepsItsSourceEncodesTheSentBlock() throws {
        var partial = AccessibilityContext(
            mode: .field,
            appName: "Slack",
            bundleId: "com.tinyspeck.slackmacgap"
        )
        partial.fieldLabel = "Message #design"

        let entry = try encode(
            .unusable(.noSurroundingText, partial: partial),
            screenshotMode: .off
        )

        XCTAssertEqual(entry["usable"] as? Bool, false)
        XCTAssertEqual(entry["unusableReason"] as? String, "noSurroundingText")
        let block = try XCTUnwrap(PromptTemplates.appContextSection(partial))
        XCTAssertEqual(entry["appContext"] as? String, block)
    }

    func testFieldGeometryIsEncoded() throws {
        var context = usableContext()
        context.fieldCharacterCount = 42
        context.fieldSelection = NSRange(location: 9, length: 6)
        context.fieldFrame = CGRect(x: 10, y: 700, width: 800, height: 40)

        let entry = try encode(.usable(context), screenshotMode: .off)

        let field = try XCTUnwrap(entry["field"] as? [String: Any])
        XCTAssertEqual(field["characterCount"] as? Int, 42)
        XCTAssertEqual(field["selectedRange"] as? [Int], [9, 6])
        XCTAssertEqual(field["readWhole"] as? Bool, false)
        XCTAssertEqual(field["frame"] as? [Double], [10, 700, 800, 40])
    }

    private func usableContext() -> AccessibilityContext {
        var context = AccessibilityContext(
            mode: .fieldAndNearby,
            appName: "Slack",
            bundleId: "com.tinyspeck.slackmacgap"
        )
        context.role = "AXTextArea"
        context.subrole = "AXContentList"
        context.windowTitle = "#design - AdGuard"
        context.fieldLabel = "Message #design"
        context.textBeforeSelection = "Hi team, "
        context.textAfterSelection = " Thanks!"
        context.nearbyText = "Anna: is the draft ready?"
        context.nearbyWalk = NearbyTextWalk(nodesVisited: 12, cutoff: nil)
        context.timings = AccessibilityContext.Timings(
            focusedElement: 1.5,
            metadata: 2.5,
            excerpt: 3.5,
            nearby: 4.5,
            total: 12.5
        )
        return context
    }

    private func encode(
        _ result: AccessibilityContextResult,
        screenshotMode: ScreenshotContextMode
    ) throws -> [String: Any] {
        let capture = RequestCapture(
            result: result,
            decision: ContextSourcePolicy.decide(
                accessibility: result,
                screenshotMode: screenshotMode
            ),
            screenshotTaken: screenshotMode != .off
        )
        let data = try JSONEncoder().encode(capture)
        let object = try JSONSerialization.jsonObject(with: data)
        return try XCTUnwrap(object as? [String: Any])
    }
}
