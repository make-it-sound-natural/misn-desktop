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

    private final class PasteSpy: VariantHandler {
        var pastes: [String] = []
        /// Where the text goes. Without it nobody hears of the paste.
        var bundle: String?

        override func handleProcessingResult(_ context: ProcessingContext) {
            pastes.append(context.correctedText)
            delegate?.variantHandler(self, didGenerateVariants: context.fullContent)
            if let bundle {
                delegate?.variantHandler(
                    self, didCompleteSuccessfully: true,
                    pastedText: context.correctedText, inApp: bundle
                )
            }
        }
    }

    /// The texts that have replaced a pasted one. No key is pressed.
    private var replacements: [String] = []
    private lazy var replacer = TextReplacer(
        verifyPaste: { _, _ in true },
        performReplacement: { [unowned self] in self.replacements.append($0) },
        lookAtPaste: { _, _ in .intact }, activate: { _ in }, comeBack: { _ in }
    )
    /// The bundles that have to be in front when the window is looked for.
    private var askedBundles: [String?] = []

    private var focus: (String, CFTypeRef?)?
    private lazy var spy = PasteSpy(
        pasteboard: NSPasteboard.withUniqueName(), statusBubble: bubble,
        frontmostBundleId: { nil }
    )

    private func makeHandler() -> ShortcutHandler {
        ShortcutHandler(
            methodChannelHandler: bridge,
            statusBubble: bubble,
            requestRecorder: nil,
            session: session,
            hasAccess: { [unowned self] in self.hasAccess },
            checkField: { [unowned self] in self.field },
            copySelection: { [unowned self] in self.copies.append($0) },
            activeApplication: { nil },
            hostedFocus: { [unowned self] in
                self.askedBundles.append($0)
                return self.focus
            },
            variantHandler: spy,
            textReplacer: replacer,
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

    @MainActor
    private func hostedSession(items: [String: String] = [:]) -> HostedSession {
        let store = MemorySessionStore()
        store.values = items
        let service = HostedSession(
            client: HostedClient(protocolClasses: [ScriptedURLProtocol.self]),
            store: store,
            defaults: UserDefaults(suiteName: UUID().uuidString) ?? .standard
        )
        bridge.useAccount(service)
        return service
    }

    @MainActor
    func testHostedWindowAndShortcut() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, accountBody), (200, variantsLeftBody), (200, variantsLeftBody)
        ])
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        choose(language: false, key: "")
        let handler = makeHandler()
        let result = await withCheckedContinuation { continuation in
            dart.call("generateVariants", [
                "mode": "misn", "generation": service.generation, "text": "window"
            ]) { continuation.resume(returning: $0 as? String) }
        }
        XCTAssertTrue(result?.contains("answer-tag") == true)
        handler.performCorrection()
        XCTAssertTrue(copies.isEmpty)
        hasAccess = true
        handler.performCorrection()
        let copy = try XCTUnwrap(copies.first)
        copy("shortcut")
        let announcements = NSPredicate { [weak self] _, _ in
            self?.dart.arguments(of: "onVariantsGenerated") != nil
        }
        let observer = XCTNSPredicateExpectation(predicate: announcements, object: nil)
        await fulfillment(of: [observer], timeout: 3)
        XCTAssertEqual(transport.requests.map { $0.url?.path }, [
            "/v1/auth/desktop/exchange", "/v1/rewrite", "/v1/rewrite"
        ])
        let captured = try XCTUnwrap(dart.arguments(of: "onTextCaptured") as? [String: Any])
        let answer = try XCTUnwrap(dart.arguments(of: "onVariantsGenerated") as? [String: Any])
        XCTAssertEqual(captured["runId"] as? String, answer["runId"] as? String)
        XCTAssertEqual(answer["mode"] as? String, "misn")
        XCTAssertNil(answer["provider"])
    }

    @MainActor
    func testContextNeverCaptured() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody)])
        defer { transport.invalidate() }
        let service = hostedSession()
        hasAccess = true
        let handler = makeHandler()
        service.selectMode(.undecided)
        handler.performCorrection()
        XCTAssertTrue(copies.isEmpty)
        try await service.exchange(ott: "one")
        handler.captureContext(replace: true)
        handler.captureContext(replace: false)
        XCTAssertTrue(copies.isEmpty)
        XCTAssertEqual(transport.requests.count, 1)
    }

    @MainActor
    func testUndecidedShortcutAsksForSetup() async {
        let service = hostedSession()
        service.selectMode(.undecided)
        hasAccess = true
        let handler = makeHandler()

        handler.performCorrection()
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        XCTAssertTrue(copies.isEmpty)
        XCTAssertEqual(dart.names, ["onRewriteFailed"])
        let failure = dart.arguments(of: "onRewriteFailed") as? [String: Any]
        XCTAssertEqual(failure?["reason"] as? String, "setup")
    }

    @MainActor
    func testSpentGuestBringsSelectionToEditor() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, guestStatus(remaining: 0))])
        defer { transport.invalidate() }
        let host = HostedClient().baseURL.host ?? ""
        let service = hostedSession(items: ["misn.guest." + host: "g"])
        service.configureMode(.misn)
        service.acceptNotice()
        try await service.restore()
        try await service.refresh()
        hasAccess = true
        focus = ("test.bundle", NSNumber(value: 1))
        let handler = makeHandler()

        handler.performCorrection()
        try XCTUnwrap(copies.last)("selection")
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }
        waiting.forEach { $0.action() }
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async { continuation.resume() }
        }

        XCTAssertEqual(dart.names, [
            "onShortcutStarted", "onTextCaptured", "onRewriteStopped", "onRewriteFailed"
        ])
        let captured = dart.arguments(of: "onTextCaptured") as? [String: Any]
        XCTAssertTrue(captured?.values.contains { $0 as? String == "selection" } == true)
        let failure = dart.arguments(of: "onRewriteFailed") as? [String: Any]
        XCTAssertEqual(failure?["reason"] as? String, "misnQuota")
        XCTAssertEqual(transport.calls, ["GET /v1/guest"])
        XCTAssertTrue(spy.pastes.isEmpty)
    }

    @MainActor
    func testCancelDuringCopyOrRequest() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody), (200, "{}")])
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        let handler = makeHandler()
        hasAccess = true
        handler.performCorrection()
        handler.performCorrection()
        let first = try XCTUnwrap(copies.first)
        first("stale")
        service.selectMode(.byok)
        let second = try XCTUnwrap(copies.last)
        second("second")
        service.selectMode(.misn)
        handler.performCorrection()
        let third = try XCTUnwrap(copies.last)
        try await service.logout()
        third("after logout")
        XCTAssertEqual(transport.requests.count, 2)
        XCTAssertNil(dart.arguments(of: "onTextCaptured"))
    }

    @MainActor
    func testHostedPasteRequiresMatchingWindow() async throws {
        let windows: [(String, CFTypeRef?)?] = [
            ("test.bundle", NSNumber(value: 2)), ("test.bundle", nil),
            nil, ("test.bundle", NSNumber(value: 1))
        ]
        let transport = ScriptedLLMTransport(responses: [(200, accountBody)] + windows.map { _ in
            (200, variantsLeftBody)
        })
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        let handler = makeHandler()
        hasAccess = true
        for (index, window) in windows.enumerated() {
            let before = dart.messages.count
            focus = index == 1 ? ("test.bundle", nil) : ("test.bundle", NSNumber(value: 1))
            handler.performCorrection()
            try XCTUnwrap(copies.last)("selection")
            focus = window
            let delivered = NSPredicate { [weak self] _, _ in
                self?.dart.messages.dropFirst(before).contains { $0.method == "onVariantsGenerated" } == true
            }
            let observer = XCTNSPredicateExpectation(predicate: delivered, object: nil)
            await fulfillment(of: [observer], timeout: 3)
            XCTAssertEqual(spy.pastes.count, index == 3 ? 1 : 0)
            XCTAssertEqual(askedBundles.suffix(2), index == 1 ? [nil] : [nil, "test.bundle"])
            XCTAssertEqual(bubble.updatedState, index == 3 ? nil : .cancelled)
            askedBundles = []
            bubble.updatedState = nil
        }
    }

    /// A signed-in user whose text comes to `bundle` with the shortcut.
    @MainActor
    private func pasteWithShortcut(
        _ handler: ShortcutHandler, into bundle: String
    ) async throws {
        hasAccess = true
        focus = (bundle, NSNumber(value: 1))
        spy.bundle = bundle
        handler.performCorrection()
        try XCTUnwrap(copies.last)("selection")
        let isPasted = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in !self.spy.pastes.isEmpty }, object: nil
        )
        await fulfillment(of: [isPasted], timeout: 3)
    }

    @MainActor
    private func replace(with text: String) async -> Bool {
        await withCheckedContinuation { continuation in
            bridge.onReplaceText?(text) { continuation.resume(returning: $0) }
        }
    }

    @MainActor
    func testAnotherStyleReplacesThePasteUntilTheRouteChanges() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, accountBody), (200, variantsLeftBody)
        ])
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        let handler = makeHandler()
        bridge.onReplaceText = { handler.replaceTextInOriginalApp($0, completion: $1) }
        let bundle = try XCTUnwrap(Bundle.main.bundleIdentifier)
        try await pasteWithShortcut(handler, into: bundle)

        let first = await replace(with: "casual")
        let second = await replace(with: "formal")
        XCTAssertTrue(first && second)
        XCTAssertEqual(replacements, ["casual", "formal"])

        service.selectMode(.byok)
        let other = await replace(with: "another text")
        XCTAssertFalse(other)
        XCTAssertEqual(replacements, ["casual", "formal"])
    }

    /// The keys were sent just before the route has changed.
    @MainActor
    func testReplacementThatEndsAfterTheRouteIsNotRemembered() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, accountBody), (200, variantsLeftBody)
        ])
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        replacer = TextReplacer(
            verifyPaste: { _, _ in true },
            performReplacement: { [unowned self] in
                self.replacements.append($0)
                DispatchQueue.main.sync { service.selectMode(.byok) }
            },
            lookAtPaste: { _, _ in .intact }, activate: { _ in }, comeBack: { _ in }
        )
        let handler = makeHandler()
        bridge.onReplaceText = { handler.replaceTextInOriginalApp($0, completion: $1) }
        let bundle = try XCTUnwrap(Bundle.main.bundleIdentifier)
        try await pasteWithShortcut(handler, into: bundle)

        _ = await replace(with: "casual")
        let isReplaced = await replace(with: "another text")

        XCTAssertFalse(isReplaced)
        XCTAssertEqual(replacements, ["casual"])
    }

    /// The server does not know the session any more, and the user has to hear
    /// that. First it refuses the balance, then the rewrite.
    @MainActor
    func testRefusedSessionAsksForSignIn() async throws {
        let host = HostedClient().baseURL.host ?? ""
        for answers in [[(401, "{}")], [(200, hostedUser), (401, "{}")]] {
            for isShortcut in [false, true] {
                let transport = ScriptedLLMTransport(responses: answers)
                defer { transport.invalidate() }
                let service = hostedSession(items: ["misn.session." + host: "s"])
                service.configureMode(.misn)
                try await service.restore()
                let handler = makeHandler()
                var reason: String?
                let before = dart.messages.count
                if isShortcut {
                    hasAccess = true
                    handler.performCorrection()
                    try XCTUnwrap(copies.last)("selection")
                } else {
                    dart.call("generateVariants", [
                        "mode": "misn", "generation": service.generation, "text": "window"
                    ]) {
                        reason = (($0 as? FlutterError)?.details as? [String: String])?["reason"]
                            ?? "no reason"
                    }
                }
                let isOver = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                    self.waiting.forEach { $0.action() }
                    self.waiting = []
                    let sent = self.dart.messages.dropFirst(before)
                    if let failure = sent.first(where: { $0.method == "onRewriteFailed" }) {
                        reason = (failure.arguments as? [String: Any])?["reason"] as? String
                    }
                    return reason != nil
                }, object: nil)
                await fulfillment(of: [isOver], timeout: 5)

                XCTAssertEqual(reason, "misnSignIn")
                XCTAssertEqual(service.snapshot()["status"] as? String, "signedOut")
                XCTAssertEqual(transport.requests.count, answers.count)
                withExtendedLifetime(handler) {}
            }
        }
    }

    /// A press that cannot start a rewrite leaves the last one alone, be it with
    /// the server or still waiting for its text.
    @MainActor
    func testPressThatCannotStartKeepsTheLastRun() async throws {
        let transport = ScriptedLLMTransport(responses: [
            (200, accountBody), (200, variantsLeftBody), (200, variantsLeftBody)
        ])
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        let handler = makeHandler()
        focus = ("test.bundle", NSNumber(value: 1))
        for isCopied in [false, true] {
            let before = dart.messages.count
            hasAccess = true
            handler.performCorrection()
            let copy = try XCTUnwrap(copies.last)
            if isCopied { copy("selection") }

            field = .init(isEditable: false, reason: "A button")
            handler.performCorrection()
            field = .init(isEditable: true, reason: nil)
            hasAccess = false
            handler.performCorrection()
            handler.captureContext(replace: true)
            if !isCopied { copy("selection") }

            let isPasted = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                self.spy.pastes.count == (isCopied ? 2 : 1)
            }, object: nil)
            await fulfillment(of: [isPasted], timeout: 3)
            let sent = dart.messages.dropFirst(before)
            XCTAssertEqual(sent.filter { $0.method == "onShortcutStarted" }.count, 1)
            XCTAssertFalse(sent.contains { $0.method == "onRewriteStopped" })
            let failures = sent.filter { $0.method == "onRewriteFailed" }
            XCTAssertEqual(failures.count, 1)
            for failure in failures {
                XCTAssertNil((failure.arguments as? [String: Any])?["runId"])
            }
        }
    }

    @MainActor
    func testReportsEarlyFailuresWithRoute() async throws {
        let transport = ScriptedLLMTransport(responses: [(200, accountBody)])
        defer { transport.invalidate() }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        let handler = makeHandler()
        func check(_ reason: String, _ action: () -> Void) async throws {
            let before = dart.messages.count
            action()
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
            let events = dart.messages.dropFirst(before)
            let failure = try XCTUnwrap(events.last?.arguments as? [String: Any])
            guard reason == "selection" else {
                // Nothing was started, so this is the failure of no run.
                XCTAssertEqual(events.map(\.method), ["onRewriteFailed"])
                XCTAssertNil(failure["runId"])
                XCTAssertEqual(failure["reason"] as? String, reason)
                return
            }
            XCTAssertEqual(events.map(\.method), ["onShortcutStarted", "onRewriteFailed"])
            let start = try XCTUnwrap(events.first?.arguments as? [String: Any])
            XCTAssertNotNil(start["runId"])
            XCTAssertEqual(start["runId"] as? String, failure["runId"] as? String)
            XCTAssertEqual(start["mode"] as? String, service.mode.rawValue)
            XCTAssertEqual(start["generation"] as? Int, service.generation)
            XCTAssertEqual(failure["reason"] as? String, reason)
        }
        try await check("access") { handler.performCorrection() }
        hasAccess = true
        try await check("selection") {
            handler.performCorrection()
            copies.last?(nil)
        }
        service.selectMode(.byok)
        choose(language: true, key: "")
        await Task.yield()
        try await check("setup") {
            handler.performCorrection()
            waiting.forEach { $0.action() }
        }
    }

    @MainActor
    func testCancelAfterHostedPost() async throws {
        let started = expectation(description: "rewrite started")
        let refreshed = expectation(description: "quota applied")
        let release = DispatchSemaphore(value: 0)
        var paths: [String] = []
        ScriptedURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            paths.append(path)
            if path == "/v1/rewrite" {
                started.fulfill()
                _ = release.wait(timeout: .now() + 5)
                return (200, variantsBody)
            }
            if path == "/v1/me" {
                return (200, hostedUser.replacingOccurrences(
                    of: #""remaining":2"#, with: #""remaining":1"#
                ))
            }
            return (200, accountBody)
        }
        let service = hostedSession()
        try await service.exchange(ott: "one")
        let handler = makeHandler()
        hasAccess = true
        service.onChange = { snapshot in
            if let quota = snapshot["quota"] as? [String: Any], quota["remaining"] as? Int == 1 {
                refreshed.fulfill()
            }
        }
        focus = ("test.bundle", NSNumber(value: 1))
        handler.performCorrection()
        try XCTUnwrap(copies.last)("pending")
        await fulfillment(of: [started], timeout: 3)
        dart.call("cancelRewrite")
        release.signal()
        await fulfillment(of: [refreshed], timeout: 3)
        await Task.yield()
        XCTAssertEqual(paths, ["/v1/auth/desktop/exchange", "/v1/rewrite", "/v1/me"])
        XCTAssertNil(dart.arguments(of: "onVariantsGenerated"))
        XCTAssertNil(dart.arguments(of: "onRewriteFailed"))
        XCTAssertEqual(dart.names.filter { $0 == "onRewriteStopped" }.count, 1)
        XCTAssertNil(bubble.updatedState)
        XCTAssertTrue(spy.pastes.isEmpty)
        withExtendedLifetime(handler) {}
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
