import FlutterMacOS
import XCTest
@testable import Make_It_Sound_Natural

/// What the window and the bubble hear of a run. No key is pressed here and no
/// provider is asked: the requests never get an answer, or a scripted one.
final class ShortcutHandlerRunTests: XCTestCase {
    private let dart = DartSideStub()
    private let bubble = MockStatusBubble()
    private var bridge: MethodChannelHandler!
    private var hasAccess = false
    private var field = AccessibilityHelper.EditabilityResult(
        isEditable: true, reason: nil
    )
    /// The copies that wait for the other app.
    private var copies: [(String?) -> Void] = []
    private var waiting: [(delay: TimeInterval, action: () -> Void)] = []
    private var session = URLSession(configuration: .silent)

    override func setUp() {
        super.setUp()
        bridge = .forTests(dart: dart)
        choose(language: true, key: "test-key")
    }

    override func tearDown() {
        // A run can outlive its test and still make a request. In a closed
        // session that crashes the app, so the session stays open.
        session.getAllTasks { $0.forEach { $0.cancel() } }
        ScriptedURLProtocol.handler = nil
        super.tearDown()
    }

    /// What the settings of the app send at the start.
    private func choose(language: Bool, key: String) {
        dart.call("setProvider", AppDefaults.openAiProvider)
        dart.call("setModel", "test-model")
        putKey(key, account: "openai_api_key")
        dart.call("getStoredApiKey")
        dart.call("setTargetProfile", ["selectionRequired": !language])
    }

    private func makeHandler() -> ShortcutHandler {
        ShortcutHandler(
            methodChannelHandler: bridge,
            statusBubble: bubble,
            requestRecorder: nil,
            session: session,
            hasAccess: { [unowned self] in self.hasAccess },
            checkField: { [unowned self] in self.field },
            copySelection: { [unowned self] in self.copies.append($0) },
            comeForward: DelayedCall { [unowned self] in
                self.waiting.append(($0, $1))
            }
        )
    }

    private func copyText(for handler: ShortcutHandler) {
        handler.rewriteSelection(
            "text",
            config: bridge.rewriteConfiguration(),
            accessibilityCapture: nil
        )
    }

    /// Time passes, the window may come to the front.
    private func passTime() {
        waiting.forEach { $0.action() }
        waiting = []
        drainMainQueue()
    }

    /// From now on the provider gives this answer.
    private func answer(_ status: Int, _ body: String) {
        session = ScriptedLLMTransport(responses: []).session
        ScriptedURLProtocol.handler = { _ in (status, body) }
    }

    /// Waits until the bubble has shown an error.
    private func waitForError() {
        waitUntil { self.bubble.updatedState != nil }
    }

    private func waitUntil(_ condition: @escaping () -> Bool) {
        let isTrue = expectation(
            for: NSPredicate { _, _ in condition() }, evaluatedWith: nil
        )
        wait(for: [isTrue], timeout: 3)
    }

    // MARK: - Before the copy

    func testWithoutAccessTheWindowSaysSoAtOnce() {
        for press in [
            { $0.performCorrection() },
            { $0.captureContext(replace: true) }
        ] as [(ShortcutHandler) -> Void] {
            let handler = makeHandler()
            let before = dart.messages.count

            press(handler)
            drainMainQueue()

            let sent = dart.messages.dropFirst(before)
            XCTAssertEqual(sent.map(\.method), ["onRewriteFailed"])
            XCTAssertEqual(
                sent.first?.arguments as? [String: String],
                RewriteFailure.noAccess.arguments
            )
            XCTAssertEqual(bubble.showCallCount, 0)
        }
    }

    func testWithoutAKeyTheBubbleComesFirstAndThenTheSettings() {
        choose(language: true, key: "")
        let handler = makeHandler()

        handler.performCorrection()
        drainMainQueue()

        XCTAssertEqual(bubble.explained, [.setup])
        XCTAssertTrue(dart.messages.isEmpty)
        XCTAssertEqual(waiting.map(\.delay), [0.7])

        passTime()
        XCTAssertEqual(dart.names, ["onRewriteFailed"])
        let failure = dart.arguments(of: "onRewriteFailed") as? [String: String]
        XCTAssertEqual(failure?["reason"], "setup")
    }

    func testNothingSelected() {
        let handler = makeHandler()

        handler.handleCaptureFailure()
        drainMainQueue()

        XCTAssertEqual(bubble.hideCallCount, 1)
        XCTAssertEqual(dart.names, ["onRewriteFailed"])
        XCTAssertEqual(
            dart.arguments(of: "onRewriteFailed") as? [String: String],
            RewriteFailure.noSelection.arguments
        )
    }

    func testNothingSelectedAfterAnotherRunWasStopped() {
        let handler = makeHandler()

        handler.handleCaptureFailure(hasStoppedRun: true)
        drainMainQueue()

        XCTAssertEqual(dart.names, ["onRewriteStopped", "onRewriteFailed"])
    }

    /// The window does not come to the front, so without the bubble the user
    /// would see nothing at all.
    func testTheBubbleShowsThatTheFieldTakesNoText() {
        hasAccess = true
        field = .init(isEditable: false, reason: "A button")
        let handler = makeHandler()

        handler.performCorrection()
        XCTAssertEqual(bubble.shownState, .error(.notEditable))

        handler.contextCapturer(ContextCapturer(), didFailWithNotEditable: "A list")
        drainMainQueue()

        XCTAssertEqual(bubble.explained, [.notEditable, .notEditable])
        XCTAssertEqual(bubble.hideCallCount, 0)
        XCTAssertEqual(dart.names, ["onNotEditable", "onNotEditable"])
        XCTAssertTrue(waiting.isEmpty)
    }

    /// Otherwise it would say «!» for a run that goes on, and then nothing.
    func testTheBubbleOfARunStaysWhenTheNextFieldTakesNoText() {
        hasAccess = true
        field = .init(isEditable: false, reason: "A button")
        let handler = makeHandler()
        copyText(for: handler)
        bubble.isRunning = true

        handler.performCorrection()
        handler.contextCapturer(ContextCapturer(), didFailWithNotEditable: "A list")
        drainMainQueue()

        XCTAssertEqual(bubble.showCallCount, 0)
        XCTAssertEqual(
            dart.names, ["onTextCaptured", "onNotEditable", "onNotEditable"]
        )

        dart.call("cancelRewrite")
        drainMainQueue()
        handler.performCorrection()
        XCTAssertEqual(bubble.shownState, .error(.notEditable))
    }

    /// A copied context has shown its own words in the bubble and taken it away.
    func testARunWithoutABubbleDoesNotHideThatTheFieldTakesNoText() {
        hasAccess = true
        field = .init(isEditable: false, reason: "A button")
        let handler = makeHandler()
        copyText(for: handler)

        handler.performCorrection()

        XCTAssertEqual(bubble.shownState, .error(.notEditable))
    }

    func testTheBubbleOfACopyStaysWhenTheNextFieldTakesNoText() {
        hasAccess = true
        let handler = makeHandler()
        handler.performCorrection()
        drainMainQueue()

        field = .init(isEditable: false, reason: "A button")
        handler.performCorrection()
        drainMainQueue()

        XCTAssertEqual(bubble.shownState, .processing)
        XCTAssertEqual(bubble.explained, [])
        XCTAssertEqual(dart.names, ["onNotEditable"])
    }

    // MARK: - A copy that another one replaces

    /// The first press stops the run, but its copy never ends.
    func testTwoPressesWithoutASelectionEndTheRun() {
        hasAccess = true
        let handler = makeHandler()
        copyText(for: handler)

        handler.performCorrection()
        handler.performCorrection()
        XCTAssertEqual(copies.count, 2)
        copies.last?(nil)
        drainMainQueue()

        XCTAssertEqual(
            dart.names, ["onTextCaptured", "onRewriteStopped", "onRewriteFailed"]
        )

        handler.performCorrection()
        copies.last?(nil)
        drainMainQueue()
        XCTAssertEqual(dart.names.last, "onRewriteFailed")
        XCTAssertEqual(dart.names.filter { $0 == "onRewriteStopped" }.count, 1)
    }

    func testTheTextOfTheSecondPressTakesThePlaceOfTheRun() {
        hasAccess = true
        let handler = makeHandler()
        copyText(for: handler)

        handler.performCorrection()
        handler.performCorrection()
        copies.last?("other text")
        drainMainQueue()

        XCTAssertEqual(dart.names, ["onTextCaptured", "onTextCaptured"])
        dart.call("cancelRewrite")
    }

    func testAContextAfterAPressEndsTheRunThatWasStopped() {
        hasAccess = true
        keepOffScreen(StatusBubble.shared)
        defer { StatusBubble.shared.hide() }
        let handler = makeHandler()
        copyText(for: handler)

        handler.performCorrection()
        handler.captureContext(replace: true)
        drainMainQueue()

        XCTAssertEqual(copies.count, 2)
        XCTAssertEqual(dart.names, ["onTextCaptured", "onRewriteStopped"])
    }

    // MARK: - After the copy

    func testWithoutALanguageTheTextStillGoesToTheWindow() {
        choose(language: false, key: "test-key")
        let handler = makeHandler()

        copyText(for: handler)
        drainMainQueue()

        XCTAssertEqual(dart.names, ["onTextCaptured", "onRewriteStopped"])
        XCTAssertEqual(bubble.explained, [.language])

        passTime()
        XCTAssertEqual(
            dart.names,
            ["onTextCaptured", "onRewriteStopped", "onRewriteFailed"]
        )
        XCTAssertEqual(
            dart.arguments(of: "onRewriteFailed") as? [String: String],
            RewriteFailure.noTargetLanguage.arguments
        )
    }

    func testAFailedRunEndsAtOnceAndTheReasonComesAfterTheBubble() {
        answer(401, #"{"error":{"message":"Wrong key"}}"#)
        let handler = makeHandler()

        copyText(for: handler)
        waitForError()
        drainMainQueue()

        XCTAssertEqual(dart.names, ["onTextCaptured", "onRewriteStopped"])
        XCTAssertEqual(bubble.explained, [.auth])
        XCTAssertEqual(waiting.map(\.delay), [0.5])

        passTime()
        XCTAssertEqual(
            dart.names,
            ["onTextCaptured", "onRewriteStopped", "onRewriteFailed"]
        )
        let failure = dart.arguments(of: "onRewriteFailed") as? [String: String]
        XCTAssertEqual(failure?["reason"], "auth")
        XCTAssertEqual(failure?["provider"], AppDefaults.openAiProvider)
    }

    func testANewerReasonTakesThePlaceOfOneThatWaits() {
        answer(500, "{}")
        let handler = makeHandler()
        copyText(for: handler)
        waitForError()
        let count = dart.messages.count

        handler.captureContext(replace: true)
        passTime()

        XCTAssertEqual(
            dart.messages.dropFirst(count).compactMap {
                ($0.arguments as? [String: String])?["reason"]
            },
            ["access"]
        )
    }

    /// The window goes on showing the run, so that it can still be stopped.
    func testAContextWithoutASelectionDoesNotEndTheRun() {
        let handler = makeHandler()
        copyText(for: handler)

        handler.contextCapturer(ContextCapturer(), didFailWithError: "Empty")
        drainMainQueue()
        XCTAssertEqual(dart.names, ["onTextCaptured", "onRewriteFailed"])

        dart.call("cancelRewrite")
        drainMainQueue()
        XCTAssertEqual(dart.names.last, "onRewriteStopped")
    }

    /// The window marks the style that is the default when the result comes.
    func testPastesTheStyleThatIsTheDefaultWhenTheAnswerComes() {
        let text = #"{\"balanced\":\"b\",\"casual\":\"c\",\"formal\":\"f\",\"concise\":\"n\"}"#
        let body = #"{"status":"completed","output":[{"type":"message","#
            + #""content":[{"type":"output_text","text":"\#(text)"}]}]}"#
        var style = StyleTone.balanced
        answer(200, body)
        ScriptedURLProtocol.handler = { _ in
            style = .formal
            return (200, body)
        }
        let task = RewriteTask(isFromShortcut: true)
        // It is never in front, so nothing is pasted here.
        task.appBundleId = "com.example.no-app"

        let handler = makeHandler()
        handler.startLlmProcessing(
            selectedText: "text",
            defaultVariant: style.rawValue,
            config: bridge.rewriteConfiguration(),
            capture: nil,
            task: task
        )
        waitUntil { handler.styleSwapper.current != nil }

        XCTAssertEqual(handler.styleSwapper.current, .formal)
    }

    /// A click on it would do nothing.
    func testAStyleWithoutATextIsNotOffered() throws {
        let content = "---BALANCED---\nb\n\n---CASUAL---\n \n\n"
            + "---FORMAL---\nf\n\n---CONCISE---\nn"

        let words = makeHandler().offerStyles(of: content, pasted: "Formal")

        guard case .styles(let offer) = words else { return XCTFail("no styles") }
        XCTAssertEqual(offer.current, .formal)
        XCTAssertEqual(offer.names, [
            .balanced: "Balanced", .formal: "Formal", .concise: "Concise"
        ])
    }

    // MARK: - Stopping

    func testTheWindowStopsARunOfTheShortcut() {
        let handler = makeHandler()
        copyText(for: handler)

        dart.call("cancelRewrite")
        drainMainQueue()

        XCTAssertEqual(dart.names, ["onTextCaptured", "onRewriteStopped"])
        XCTAssertEqual(bubble.hideCallCount, 1)

        dart.call("cancelRewrite")
        drainMainQueue()
        XCTAssertEqual(dart.names.count, 2)
        XCTAssertEqual(bubble.hideCallCount, 1)
    }

    func testARewriteOfTheWindowHearsOfItsEndItself() {
        let handler = makeHandler()
        var reply: FlutterError?
        dart.call("generateVariants", "text") { reply = $0 as? FlutterError }

        dart.call("cancelRewrite")
        drainMainQueue()

        XCTAssertEqual(reply?.code, "CANCELLED")
        XCTAssertTrue(dart.messages.isEmpty)
        XCTAssertEqual(bubble.hideCallCount, 0)
        withExtendedLifetime(handler) {}
    }

    func testAShortcutTakesThePlaceOfARewriteOfTheWindow() {
        let handler = makeHandler()
        var heardBefore: [String]?
        var reply: FlutterError?
        dart.call("generateVariants", "text") {
            reply = $0 as? FlutterError
            heardBefore = self.dart.names
        }

        copyText(for: handler)
        drainMainQueue()

        XCTAssertEqual(reply?.code, "CANCELLED")
        XCTAssertEqual(heardBefore, ["onTextCaptured"])
        XCTAssertEqual(dart.names, ["onTextCaptured"])
    }

    func testARewriteOfTheWindowStopsARunOfTheShortcut() {
        let handler = makeHandler()
        copyText(for: handler)

        dart.call("generateVariants", "other text")
        drainMainQueue()

        XCTAssertEqual(bubble.hideCallCount, 1)
        XCTAssertEqual(dart.names, ["onTextCaptured", "onRewriteStopped"])
        dart.call("cancelRewrite")
    }

    // MARK: - The answer for the window

    func testTheWindowGetsTheReasonWithTheError() {
        answer(429, #"{"error":{"message":"Too many requests"}}"#)
        let handler = makeHandler()
        let isAnswered = expectation(description: "the call has ended")
        var reply: FlutterError?
        dart.call("generateVariants", "text") {
            reply = $0 as? FlutterError
            isAnswered.fulfill()
        }
        wait(for: [isAnswered], timeout: 3)
        drainMainQueue()

        XCTAssertEqual(reply?.code, "API_ERROR")
        let details = reply?.details as? [String: String]
        XCTAssertEqual(details?["reason"], "limit")
        XCTAssertEqual(details?["message"], reply?.message)
        // The answer says it all, no message comes on top.
        XCTAssertTrue(dart.messages.isEmpty)
        withExtendedLifetime(handler) {}
    }
}

private extension URLSessionConfiguration {
    /// Requests wait for ever.
    static var silent: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SilentURLProtocol.self]
        return configuration
    }
}

private final class SilentURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(
        for request: URLRequest
    ) -> URLRequest {
        request
    }

    override func startLoading() {}

    override func stopLoading() {}
}
