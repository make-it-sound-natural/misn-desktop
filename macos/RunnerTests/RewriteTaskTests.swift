import XCTest
@testable import Make_It_Sound_Natural

/// One rewrite at a time, and none that is heard of after it was stopped.
final class RewriteTaskTests: XCTestCase {
    private var cancelled: [String] = []

    private func start(_ name: String, in slot: RewriteSlot) -> RewriteTask {
        slot.start { [weak self] in self?.cancelled.append(name) }
    }

    func testANewRewriteTakesThePlaceOfTheLast() {
        let slot = RewriteSlot()

        let first = start("first", in: slot)
        let second = start("second", in: slot)

        XCTAssertFalse(first.isRunning)
        XCTAssertTrue(second.isRunning)
        XCTAssertEqual(cancelled, ["first"])
    }

    func testStopping() {
        let slot = RewriteSlot()
        let task = start("only", in: slot)

        slot.cancel()
        slot.cancel()

        XCTAssertFalse(task.finish())
        XCTAssertEqual(cancelled, ["only"])
    }

    func testAFinishedRewriteCannotBeCancelled() {
        let slot = RewriteSlot()
        let task = start("only", in: slot)

        XCTAssertTrue(task.finish())
        slot.cancel()

        XCTAssertFalse(task.finish())
        XCTAssertTrue(cancelled.isEmpty)
    }

    func testStoppingOnlyWhatTheShortcutHasStarted() {
        let slot = RewriteSlot()
        let window = start("window", in: slot)
        XCTAssertFalse(slot.cancelShortcutRun())
        XCTAssertTrue(window.isRunning)

        let shortcut = slot.start(isFromShortcut: true)
        XCTAssertTrue(slot.cancelShortcutRun())
        XCTAssertFalse(shortcut.isRunning)
        XCTAssertFalse(slot.cancelShortcutRun())
    }

    func testTheProviderIsNotAskedAfterACancel() {
        let task = RewriteTask()
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let request = session.dataTask(with: URL(fileURLWithPath: "/dev/null"))

        task.cancel()
        task.send(request)

        XCTAssertNotEqual(request.state, .running)
        XCTAssertNotEqual(request.state, .suspended)
    }

    /// The answer of the provider comes too late: no text, no error message.
    func testNobodyHearsOfACancelledRewrite() {
        let transport = ScriptedLLMTransport(responses: [])
        defer { transport.invalidate() }
        let task = RewriteTask()
        ScriptedURLProtocol.handler = { _ in
            task.cancel()
            return (401, "{}")
        }
        let delegate = CapturingLLMDelegate()
        let service = LLMService(session: transport.session)
        service.delegate = delegate
        let isSilent = expectation(description: "no completion")
        isSilent.isInverted = true

        service.processText(
            "text", config: configuration, origin: .rewrite, task: task
        ) { _, _, _ in isSilent.fulfill() }

        wait(for: [isSilent], timeout: 0.5)
        XCTAssertFalse(task.isRunning)
        XCTAssertNil(delegate.error)
    }

    private var configuration: LLMService.Configuration {
        LLMService.Configuration(
            provider: AppDefaults.openAiProvider,
            apiKey: "test-key",
            openRouterApiKey: "",
            customProviderApiKey: "",
            customProviderBaseUrl: nil,
            model: "test-model",
            customPrompt: nil,
            context: nil,
            targetProfileInstruction: nil
        )
    }
}
