import XCTest
@testable import Make_It_Sound_Natural

/// Records calls for `StatusBubbleControlling` without a real `NSPanel`.
final class MockStatusBubble: StatusBubbleControlling {
    var isShowingError = false
    var hideCallCount = 0
    var showCallCount = 0
    var shownState: StatusBubble.State?
    var updateStateCallCount = 0
    var updatedState: StatusBubble.State?
    var explained: [RewriteFailureReason] = []
    /// The style that was pasted, if the bubble has offered others for it.
    var offeredStyle: StyleTone?

    func show(at position: NSPoint, state: StatusBubble.State) {
        showCallCount += 1
        shownState = state
    }

    func hide() {
        hideCallCount += 1
    }

    func updateState(_ state: StatusBubble.State) {
        updateStateCallCount += 1
        updatedState = state
    }

    func explain(_ reason: RewriteFailureReason) {
        explained.append(reason)
    }

    func offer(_ words: BubbleWords) {
        if case .styles(let offer) = words { offeredStyle = offer.current }
    }
}

final class ShortcutHandlerVariantCompletionTests: XCTestCase {

    func testIncompleteSetupShowsAnErrorEvenWithoutASettingsListener() {
        for (provider, model, message) in [
            ("", "", "Choose a provider and model in Settings."),
            ("openrouter", "", "Add a model for the selected provider in Settings."),
            ("openrouter", "acme/writer", "Add an API key for the selected provider in Settings.")
        ] {
            let bubble = MockStatusBubble()
            let handler = ShortcutHandler(methodChannelHandler: nil, statusBubble: bubble, requestRecorder: nil)
            let config = LLMService.Configuration(
                provider: provider, apiKey: "unrelated", openRouterApiKey: " ",
                customProviderApiKey: "", customProviderBaseUrl: nil, model: model,
                customPrompt: nil, context: nil, targetProfileInstruction: nil
            )
            var requestedSettings = false
            handler.captureAndProcessText(config: config) { requestedSettings = true }
            XCTAssertTrue(requestedSettings)
            XCTAssertEqual(bubble.shownState, .error(message: message))
        }
    }

    /// Regression: success completion must not call `hide()`; the bubble already
    /// moved to `.success` via `VariantHandler` → `updateState`, which schedules
    /// auto-dismiss. A redundant `hide()` here raced the timer and dismissed too
    /// early.
    func testDidCompleteSuccessfullyTrueDoesNotHideBubble() {
        let bubble = MockStatusBubble()
        let handler = ShortcutHandler(
            methodChannelHandler: nil,
            statusBubble: bubble,
            requestRecorder: nil
        )

        handler.variantHandler(
            VariantHandler(),
            didCompleteSuccessfully: true,
            pastedText: "hello",
            inApp: "com.example.editor"
        )

        XCTAssertEqual(
            bubble.hideCallCount,
            0,
            "Success completion must not hide the bubble"
        )
    }

    func testDidCompleteSuccessfullyFalseDoesNotHideBubble() {
        let bubble = MockStatusBubble()
        let handler = ShortcutHandler(
            methodChannelHandler: nil,
            statusBubble: bubble,
            requestRecorder: nil
        )

        handler.variantHandler(
            VariantHandler(),
            didCompleteSuccessfully: false,
            pastedText: nil,
            inApp: nil
        )

        XCTAssertEqual(bubble.hideCallCount, 0)
    }
}
