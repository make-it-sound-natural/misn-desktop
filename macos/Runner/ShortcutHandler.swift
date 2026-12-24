import Cocoa
import Carbon

class ShortcutHandler: ShortcutManagerDelegate, LLMServiceDelegate,
                       ContextCapturerDelegate, VariantHandlerDelegate {
    private(set) var methodChannelHandler: MethodChannelHandler?
    private(set) var shortcutManager: ShortcutManager?
    private var textReplacer: TextReplacer?
    private(set) var llmService: LLMService
    private var contextCapturer: ContextCapturer
    private var variantHandler: VariantHandler
    private var dispatcher = ShortcutDispatcher()

    let statusBubble: StatusBubbleControlling
    private(set) lazy var styleSwapper = StyleSwapper(
        replace: { [weak self] in
            self?.replaceTextInOriginalApp($0, source: .bubble, completion: $1)
        },
        onTaken: { [weak self] in self?.styleTaken($0, $1) }
    )
    private let contextCollector: ContextSourceCollector
    private let hasAccess: () -> Bool
    private let checkField: () -> AccessibilityHelper.EditabilityResult
    private let copySelection: ClipboardService.CopySelection

    private var lastActiveAppBundleId: String?

    /// The exact text this app last pasted into another application, together
    /// with where it went.
    ///
    /// Cleared whenever a run starts or its paste is skipped, so a stale value
    /// can never authorise an undo in an app we did not just write to. Text
    /// and destination live in one value because they are only ever true as a
    /// pair — recording them separately let a second run pair the text of one
    /// run with the destination of the next.
    ///
    /// Owned by the main queue. The completion arrives on a `URLSession`
    /// thread and `TextReplacer` reports from a background queue, so an
    /// unsynchronised pair would be a data race, and the undo decision would
    /// be read while another thread was halfway through rewriting it.
    private var lastPaste: (text: String, bundleId: String)?
    private var lastActiveWindowID: CGWindowID?
    private var lastCursorPosition: NSPoint?

    private let rewrites = RewriteSlot()
    /// The shortcut has stopped a run that our window still shows. The next copy
    /// that ends pays that, and a copy that a newer one replaces never ends.
    private var isEndOwed = false
    /// Our window comes to the front a moment after a failure. A new press
    /// drops that, or the window would take the focus from the new run.
    let comeForward: DelayedCall

    let appLog = AppLog(category: "ShortcutHandler")

    static var defaultCustomizablePrompt: String {
        PromptTemplates.defaultCustomizablePrompt
    }

    /// - Parameters:
    ///   - methodChannelHandler: Flutter bridge; `nil` only for unit tests.
    ///   - statusBubble: Injected bubble; default is `StatusBubble.shared`.
    ///   - contextCollector: App context and screenshot capture.
    ///   - requestRecorder: Records shortcut and Rewrite requests when enabled.
    ///   - session: Sends the requests to the provider.
    ///   - hasAccess: Whether macOS lets this app read and write in other apps.
    ///     The default asks the user for it when it is missing.
    ///   - checkField: Whether the cursor is in a field that takes text.
    ///   - copySelection: Copies the selected text of the other app.
    ///   - comeForward: Waits before our window covers the other app.
    init(
        methodChannelHandler: MethodChannelHandler? = nil,
        statusBubble: StatusBubbleControlling = StatusBubble.shared,
        contextCollector: ContextSourceCollector = ContextSourceCollector(),
        requestRecorder: RequestRecorder?,
        session: URLSession = .shared,
        hasAccess: @escaping () -> Bool = AccessibilityHelper.checkPermissions,
        checkField: @escaping () -> AccessibilityHelper.EditabilityResult
            = AccessibilityHelper.checkFocusedElementIsEditable,
        copySelection: @escaping ClipboardService.CopySelection
            = ClipboardService.copySelection,
        comeForward: DelayedCall = DelayedCall()
    ) {
        self.methodChannelHandler = methodChannelHandler
        self.statusBubble = statusBubble
        self.contextCollector = contextCollector
        self.hasAccess = hasAccess
        self.checkField = checkField
        self.copySelection = copySelection
        self.comeForward = comeForward
        self.llmService = LLMService(session: session, recorder: requestRecorder)
        self.contextCapturer = ContextCapturer(
            checkField: checkField, copySelection: copySelection
        )
        self.variantHandler = VariantHandler(statusBubble: statusBubble)

        self.shortcutManager = ShortcutManager(delegate: self)
        self.textReplacer = TextReplacer()

        self.llmService.delegate = self
        self.contextCapturer.delegate = self
        self.variantHandler.delegate = self
        self.dispatcher.actionHandler = self

        setupMethodChannelCallbacks()
    }

    private func setupMethodChannelCallbacks() {
        self.methodChannelHandler?.onGenerateVariants = { [weak self] text, completion in
            guard let self, let bridge = self.methodChannelHandler else {
                completion(.failure(.failed(.unknown)))
                return
            }

            self.comeForward.cancel()
            if bridge.requiresTargetProfileSelection() {
                completion(.failure(.failed(.noTargetLanguage)))
                return
            }

            let config = bridge.rewriteConfiguration()
            self.stopShortcutRun()

            // Surface the failure instead of reporting an empty success:
            // the Dart side turns an error into the auth-failure banner, and
            // a nil body with no error reads as "the model returned nothing".
            let task = self.rewrites.start { completion(.failure(.cancelled)) }
            self.llmService.processText(
                text, config: config, origin: .rewrite, task: task
            ) { fullContent, _, _ in
                if let fullContent {
                    completion(.success(fullContent))
                } else {
                    completion(.failure(.failed(task.failure ?? .unknown)))
                }
            }
        }

        self.methodChannelHandler?.onCancelRewrite = { [weak self] in
            self?.cancelRewrite()
        }

        self.methodChannelHandler?.onUpdateCorrectionShortcut = { [weak self] shortcut in
            self?.shortcutManager?.updateCorrectionShortcut(shortcut)
        }

        self.methodChannelHandler?.onUpdateReplaceShortcut = { [weak self] shortcut in
            self?.shortcutManager?.updateReplaceShortcut(shortcut)
        }

        self.methodChannelHandler?.onUpdateAppendShortcut = { [weak self] shortcut in
            self?.shortcutManager?.updateAppendShortcut(shortcut)
        }

        self.methodChannelHandler?.onValidateShortcut = { [weak self] (shortcut, completion) in
            self?.shortcutManager?.validateShortcut(shortcut, completion: completion)
        }

        self.methodChannelHandler?.onDisableShortcuts = { [weak self] in
            self?.shortcutManager?.disableShortcuts()
        }

        self.methodChannelHandler?.onEnableShortcuts = { [weak self] in
            self?.shortcutManager?.enableShortcuts()
        }
    }

    /// The window stops the running rewrite, whoever has started it.
    private func cancelRewrite() {
        stopShortcutRun()
        rewrites.cancel()
    }

    /// The call of a rewrite of the window ends by itself. Of a run of the
    /// shortcut the window has to be told, and the bubble would go on turning.
    private func stopShortcutRun() {
        guard rewrites.cancelShortcutRun() else { return }
        statusBubble.hide()
        methodChannelHandler?.sendRewriteStopped()
    }

    func registerShortcut() {
        shortcutManager?.registerShortcut()
    }

    func replaceTextInOriginalApp(
        _ text: String,
        source: TextReplacer.Source = .window,
        completion: @escaping (Bool) -> Void
    ) {
        // The paste record is owned by the main queue, so read it there.
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let textReplacer = self.textReplacer else {
                completion(false)
                return
            }

            let target = self.lastActiveAppBundleId
            let pasted = self.lastPaste.flatMap {
                $0.bundleId == target ? $0.text : nil
            }

            textReplacer.replaceTextInOriginalApp(
                text,
                lastActiveAppBundleId: target,
                previouslyPastedText: pasted,
                source: source
            ) { [weak self] replaced in
                // TextReplacer reports on the main queue.
                if let self = self {
                    // Track what now sits in the field so a second swap can
                    // undo it; a skipped swap leaves nothing to undo.
                    if replaced, let target = target {
                        self.lastPaste = (text: text, bundleId: target)
                    } else {
                        self.lastPaste = nil
                    }
                }
                completion(replaced)
            }
        }
    }

    /// Show setup feedback even while onboarding has no Settings listener.
    func captureAndProcessText(config: LLMService.Configuration, openSettings: () -> Void) {
        if config.setupError != nil {
            statusBubble.show(at: NSEvent.mouseLocation, state: .error(.setup))
            openSettings()
            return
        }
        // Without it the copy brings nothing, and the user would only hear
        // that no text is selected.
        guard hasAccess() else {
            report(.noAccess)
            return
        }
        guard validateEditability() else { return }
        // Our window would take the focus from the app with the text.
        comeForward.cancel()
        // The last run would paste through the same clipboard that now takes
        // the next text.
        if rewrites.cancelShortcutRun() { isEndOwed = true }
        // Started before Cmd+C so the read overlaps the clipboard poll.
        let accessibilityCapture = startAccessibilityContextCapture()
        trackActiveApplication()
        performTextCaptureAndProcess(
            config: config,
            accessibilityCapture: accessibilityCapture
        )
    }

    private func startAccessibilityContextCapture()
        -> PendingAccessibilityContextCapture? {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            return nil
        }
        let mode = methodChannelHandler?.getAccessibilityContextMode() ?? .off
        appLog.log("App context mode: \(mode.rawValue)")
        return contextCollector.startAccessibilityCapture(
            AccessibilityContextRequest(
                mode: mode,
                processID: app.processIdentifier,
                appName: app.localizedName,
                bundleId: app.bundleIdentifier,
                bundleURL: app.bundleURL
            )
        )
    }

    private func validateEditability() -> Bool {
        let editabilityResult = checkField()
        if !editabilityResult.isEditable {
            appLog.log(
                "Focused element is not editable: " +
                (editabilityResult.reason ?? "unknown reason")
            )
            handleNotEditable(
                editabilityResult.reason ?? "Focus on a text field to use this shortcut"
            )
            return false
        }
        return true
    }

    private func trackActiveApplication() {
        DispatchQueue.main.async {
            // A new run invalidates any earlier paste we might have undone.
            // Cleared on the same queue that owns the record, and in the same
            // block that records the new front app, so the two can never be
            // observed out of step.
            self.lastPaste = nil
            if let frontApp = NSWorkspace.shared.frontmostApplication {
                self.lastActiveAppBundleId = frontApp.bundleIdentifier
                self.lastActiveWindowID = AccessibilityHelper.focusedWindowID(
                    for: frontApp
                )
                self.appLog.log(
                    "Active app captured: " +
                    (self.lastActiveAppBundleId ?? "unknown")
                )
                let windowID = self.lastActiveWindowID.map(String.init)
                    ?? "unknown"
                self.appLog.log("Active window id captured: \(windowID)")
            }

            self.lastCursorPosition = NSEvent.mouseLocation
            if let cursorPos = self.lastCursorPosition {
                self.appLog.log("Cursor position captured: \(cursorPos)")
                self.statusBubble.show(at: cursorPos, state: .processing)
            }
        }
    }

    private func performTextCaptureAndProcess(
        config: LLMService.Configuration,
        accessibilityCapture: PendingAccessibilityContextCapture?
    ) {
        appLog.log("Starting text capture sequence")

        copySelection { [weak self] capturedText in
            guard let self = self else { return }
            let hasStoppedRun = self.isEndOwed
            self.isEndOwed = false

            guard let selectedText = capturedText, !selectedText.isEmpty else {
                self.handleCaptureFailure(hasStoppedRun: hasStoppedRun)
                return
            }

            self.rewriteSelection(
                selectedText,
                config: config,
                accessibilityCapture: accessibilityCapture
            )
        }
    }

    /// Runs once the text is copied. From here on the window shows the run.
    func rewriteSelection(
        _ selectedText: String,
        config: LLMService.Configuration,
        accessibilityCapture: PendingAccessibilityContextCapture?
    ) {
        appLog.log(
            "Text captured (length: \(selectedText.count)). Sending to UI."
        )
        // Told first: a rewrite of the window ends with the next line, and the
        // window should know by then that another one has taken its place.
        methodChannelHandler?.sendTextCaptured(selectedText)
        let task = rewrites.start(isFromShortcut: true)
        task.appBundleId = lastActiveAppBundleId

        if methodChannelHandler?.requiresTargetProfileSelection() == true {
            task.finish()
            endRun(with: .noTargetLanguage)
            return
        }

        let target = ScreenshotTarget(
            bundleId: lastActiveAppBundleId,
            windowID: lastActiveWindowID,
            cursorLocation: lastCursorPosition
        )
        Task { [weak self] in
            guard let self = self else { return }
            let screenshotMode = self.methodChannelHandler?
                .getScreenshotContextMode() ?? .off
            self.appLog.log("Screenshot context mode: \(screenshotMode.rawValue)")
            let collected = await self.contextCollector.collect(
                accessibility: accessibilityCapture,
                copiedText: selectedText,
                screenshotMode: screenshotMode,
                screenshotTarget: target
            )
            guard task.isRunning else { return }
            task.screenshotWarning = collected.screenshot.warning

            var request = config
            request.screenshotAttachment = collected.screenshot.attachment
            request.accessibilityContext = collected.accessibilityContext
            request.accessibilityFallbackReason = collected.accessibilityFallbackReason

            self.startLlmProcessing(
                selectedText: selectedText,
                defaultVariant: self.methodChannelHandler?
                    .getDefaultVariant() ?? AppDefaults.variant,
                config: request,
                capture: collected.capture,
                task: task
            )
        }
    }

    /// Sends the captured selection and pastes the variant if focus permits.
    ///
    /// - Parameter defaultVariant: The style to paste. It is read when the
    ///   answer is there, because the user may choose another one until then,
    ///   and the window marks the one that is the default at that moment.
    func startLlmProcessing(
        selectedText: String,
        defaultVariant: @escaping @autoclosure () -> String,
        config: LLMService.Configuration,
        capture: RequestCapture?,
        task: RewriteTask? = nil
    ) {
        let task = task ?? rewrites.start(isFromShortcut: true)
        llmService.processText(
            selectedText, config: config, origin: .shortcut(capture: capture),
            task: task
        ) { fullContent, _, record in
            let style = defaultVariant()
            guard let fullContent, let variant = self.llmService.pasteableVariant(
                from: fullContent,
                variant: style
            ) else {
                if let fullContent {
                    // The service finished this record without an error.
                    record?.finish(
                        content: fullContent,
                        error: "The model returned an empty rewrite."
                    )
                }
                self.handleRewriteFailure(task.failure ?? .unknown)
                return
            }

            let processingContext = VariantHandler.ProcessingContext(
                fullContent: fullContent,
                correctedText: variant,
                words: self.offerStyles(of: fullContent, pasted: style),
                lastActiveAppBundleId: task.appBundleId,
                simulateKeyPress: { keyCode, flags in
                    CommandKey.press(keyCode, flags)
                    // Recorded where the paste is sent: VariantHandler skips
                    // the paste when the frontmost app changed.
                    record?.setPastedVariant(variant)
                },
                log: self.appLog.log
            )

            let isPasted = self.variantHandler.handleProcessingResult(processingContext)
            // Only now, our window must not get in the way of the paste. And
            // without a paste the window has more important news.
            if isPasted, let warning = task.screenshotWarning {
                self.methodChannelHandler?.sendScreenshotSkipped(warning)
            }
        }
    }

    // MARK: - ShortcutManagerDelegate

    func shortcutManager(_ manager: ShortcutManager, didTriggerHotKeyWithID id: UInt32) {
        appLog.log("Shortcut triggered with ID: \(id)")
        if let tone = StyleTone(shortcutID: id) {
            styleSwapper.take(tone)
        } else {
            // A style that is being taken would paste into the text that the
            // next run copies.
            styleSwapper.stop()
            textReplacer?.cancel()
            dispatcher.dispatch(shortcutID: id)
        }
    }

    // MARK: - LLMServiceDelegate

    func llmService(_ service: LLMService, didReceiveTimingData: (String, TimeInterval)) {
        let (model, duration) = didReceiveTimingData
        appLog.log("LLM timing - Model: \(model), Duration: \(duration)s")
        methodChannelHandler?.sendTimingData(model: model, seconds: duration)
    }

    // MARK: - ContextCapturerDelegate

    func contextCapturer(_ capturer: ContextCapturer, didCaptureText text: String, replace: Bool) {
        appLog.log(
            "Context captured (length: \(text.count), replace: \(replace))"
        )
        methodChannelHandler?.sendStoreContext(text: text, replace: replace)
    }

    func contextCapturer(_ capturer: ContextCapturer, didFailWithError error: String) {
        appLog.log("Context capture error: \(error)")
        report(RewriteFailure(reason: .selection, message: error))
    }

    func contextCapturer(_ capturer: ContextCapturer, didFailWithNotEditable reason: String) {
        appLog.log("Not editable: \(reason)")
        handleNotEditable(reason)
    }

    // MARK: - VariantHandlerDelegate

    func variantHandler(_ handler: VariantHandler, didGenerateVariants content: String) {
        appLog.log("Variants generated (length: \(content.count))")
        methodChannelHandler?.sendVariantsGenerated(content)
    }

    func variantHandler(_ handler: VariantHandler, didChangeWindow: Bool) {
        if didChangeWindow {
            appLog.log("Window changed during processing")
            methodChannelHandler?.sendStatus("window_changed")
        }
    }

    func variantHandler(
        _ handler: VariantHandler,
        didCompleteSuccessfully: Bool,
        pastedText: String?,
        inApp bundleId: String?
    ) {
        guard didCompleteSuccessfully else { return }
        appLog.log("Processing completed successfully")

        // Only this branch actually pastes, so only it may authorise a later
        // undo. Arrives on the URLSession callback thread; hop to the queue
        // that owns the record.
        if let pastedText = pastedText, let bundleId = bundleId {
            DispatchQueue.main.async {
                self.lastPaste = (text: pastedText, bundleId: bundleId)
            }
        }
        methodChannelHandler?.sendSuccess()
        // `updateState(.success)` already schedules auto-dismiss; do not hide here.
    }
}

// MARK: - ShortcutActionHandler

extension ShortcutHandler: ShortcutActionHandler {
    func performCorrection() {
        guard let config = methodChannelHandler?.rewriteConfiguration() else { return }
        captureAndProcessText(config: config) {
            askForSetup(RewriteFailure(
                reason: .setup, message: config.setupError ?? ""
            ))
        }
    }

    func captureContext(replace: Bool) {
        guard hasAccess() else {
            report(.noAccess)
            return
        }
        comeForward.cancel()
        // This copy takes the place of one that still waits for a text.
        if isEndOwed {
            isEndOwed = false
            methodChannelHandler?.sendRewriteStopped()
        }
        contextCapturer.captureAndStoreContext(replace: replace)
    }
}
