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
    private var copyId = UUID()

    var runIdentifier: String? { methodChannelHandler?.currentRun?["runId"] as? String }

    private var misn: Bool {
        MainActor.assumeIsolated { methodChannelHandler?.accountSession?.mode == .misn }
    }

    private func clearPendingCopy() {
        copyId = UUID()
        isEndOwed = false
        comeForward.cancel()
    }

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
    typealias HostedFocus = (bundle: String, window: CFTypeRef?)

    /// Says which window has the focus. A given bundle has to be in front, or
    /// its app is not asked at all.
    typealias FindHostedFocus = (_ bundle: String?) -> HostedFocus?

    /// An app that hangs must not hold up our window for longer than this.
    private static let focusTimeout: Float = 0.5

    private let hostedFocus: FindHostedFocus
    private let activeApplication: () -> NSRunningApplication?
    private let copySelection: ClipboardService.CopySelection

    private var lastActiveAppBundleId: String?

    /// The exact text this app last pasted into another application, together
    /// with where it went.
    ///
    /// Cleared whenever a run starts, its paste is skipped or the route changes,
    /// so a stale value can never authorise an undo in an app we did not just
    /// write to. Text and destination live in one value because they are only
    /// ever true as a pair — recorded separately, a second run could pair the
    /// text of one run with the destination of the next.
    ///
    /// Owned by the main queue. Results are delivered there, and
    /// `TextReplacer` reports there what has become of a replacement.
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
        activeApplication: @escaping () -> NSRunningApplication? = {
            NSWorkspace.shared.frontmostApplication
        },
        hostedFocus: FindHostedFocus? = nil,
        variantHandler: VariantHandler? = nil,
        textReplacer: TextReplacer = TextReplacer(),
        comeForward: DelayedCall = DelayedCall()
    ) {
        self.hostedFocus = hostedFocus ?? { expected in
            guard let app = activeApplication(), let bundle = app.bundleIdentifier,
                  expected == nil || bundle == expected,
                  let focus = AccessibilityHelper.focusedWindow(
                      for: app, timeout: Self.focusTimeout
                  ) else { return nil }
            if let number = focus.number { return (bundle, NSNumber(value: number)) }
            return (bundle, focus.element)
        }
        self.activeApplication = activeApplication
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
        self.variantHandler = variantHandler ?? VariantHandler(statusBubble: statusBubble)

        self.shortcutManager = ShortcutManager(delegate: self)
        self.textReplacer = textReplacer

        self.llmService.delegate = self
        self.contextCapturer.delegate = self
        self.variantHandler.delegate = self
        self.dispatcher.actionHandler = self

        setupMethodChannelCallbacks()
    }

    private func generateFromWindow(
        _ text: String,
        completion: @escaping (Result<String, RewriteEnd>) -> Void
    ) {
        guard let bridge = methodChannelHandler else {
            completion(.failure(.failed(.unknown)))
            return
        }

        clearPendingCopy()
        stopShortcutRun()
        bridge.currentRun = nil
        if misn {
            let task = rewrites.start { completion(.failure(.cancelled)) }
            MainActor.assumeIsolated {
                bridge.accountSession?.rewrite(text: text, task: task) { outcome in
                    if task.finish() { completion(outcome) }
                }
            }
            return
        }
        if bridge.requiresTargetProfileSelection() {
            completion(.failure(.failed(.noTargetLanguage)))
            return
        }

        let config = bridge.rewriteConfiguration()

        // Surface the failure instead of reporting an empty success:
        // the Dart side turns an error into the auth-failure banner, and
        // a nil body with no error reads as "the model returned nothing".
        let task = rewrites.start { completion(.failure(.cancelled)) }
        llmService.processText(
            text, config: config, origin: .rewrite, task: task
        ) { fullContent, _, _ in
            if let fullContent {
                completion(.success(fullContent))
            } else {
                completion(.failure(.failed(task.failure ?? .unknown)))
            }
        }
    }

    private func setupMethodChannelCallbacks() {
        methodChannelHandler?.cancelRoute = { [weak self] in
            self?.cancelRewrite()
            self?.styleSwapper.stop()
            self?.textReplacer?.cancel()
            self?.lastPaste = nil
            self?.statusBubble.hide()
        }
        self.methodChannelHandler?.onGenerateVariants = { [weak self] text, completion in
            guard let self else {
                completion(.failure(.cancelled))
                return
            }
            self.generateFromWindow(text, completion: completion)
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
        clearPendingCopy()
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
        if let bridge = methodChannelHandler {
            guard MainActor.assumeIsolated({ bridge.hosted.configured }) else { return }
        }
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

            let paste = self.lastPaste
            textReplacer.replaceTextInOriginalApp(
                text,
                lastActiveAppBundleId: paste?.bundleId,
                previouslyPastedText: paste?.text,
                source: source
            ) { [weak self] replaced in
                // TextReplacer reports on the main queue. Meanwhile a new run or
                // another route may have cleared the record, and it stays so.
                if let self, let paste, let last = self.lastPaste, last == paste {
                    // Track what now sits in the field so a second swap can
                    // undo it; a skipped swap leaves nothing to undo.
                    self.lastPaste = replaced ? (text, paste.bundleId) : nil
                }
                completion(replaced)
            }
        }
    }

    /// Show setup feedback even while onboarding has no Settings listener.
    func captureAndProcessText(config: LLMService.Configuration?, openSettings: () -> Void) {
        if config?.setupError != nil {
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
        styleSwapper.stop()
        takePlaceOfLastRun(provider: config?.provider)
        // Started before Cmd+C so the read overlaps the clipboard poll.
        let accessibilityCapture = config == nil ? nil : startAccessibilityContextCapture()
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
        // The copy callback may complete synchronously. Capture its target
        // before starting the copy to avoid reusing a previous window.
        if !Thread.isMainThread {
            DispatchQueue.main.sync { self.trackActiveApplication() }
            return
        }

        // A new run invalidates any earlier paste we might have undone.
        // Cleared on the same queue that owns the record, and in the same
        // block that records the new front app, so the two can never be
        // observed out of step.
        self.lastPaste = nil
        self.lastActiveAppBundleId = nil
        self.lastActiveWindowID = nil
        if !misn, let frontApp = self.activeApplication() {
            self.lastActiveAppBundleId = frontApp.bundleIdentifier
            self.lastActiveWindowID = AccessibilityHelper.focusedWindowID(for: frontApp)
            let bundle = self.lastActiveAppBundleId ?? "unknown"
            self.appLog.log("Active app captured: \(bundle)")
            let windowID = self.lastActiveWindowID.map(String.init) ?? "unknown"
            self.appLog.log("Active window id captured: \(windowID)")
        }

        self.lastCursorPosition = NSEvent.mouseLocation
        if let cursorPos = self.lastCursorPosition {
            if !misn { self.appLog.log("Cursor position captured: \(cursorPos)") }
            self.statusBubble.show(at: cursorPos, state: .processing)
        }
    }

    private func performTextCaptureAndProcess(
        config: LLMService.Configuration?,
        accessibilityCapture: PendingAccessibilityContextCapture?
    ) {
        appLog.log("Starting text capture sequence")

        copyId = UUID()
        let current = copyId
        let target = config == nil ? hostedFocus(nil) : nil
        copySelection { [weak self] capturedText in
            guard let self, self.copyId == current else { return }
            self.copyId = UUID()
            let hasStoppedRun = self.isEndOwed
            self.isEndOwed = false

            guard let selectedText = capturedText, !selectedText.isEmpty else {
                self.handleCaptureFailure(hasStoppedRun: hasStoppedRun)
                return
            }

            guard let config else {
                self.startHostedShortcut(selectedText, target: target)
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
        task.runId = runIdentifier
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
        task.runId = runIdentifier
        llmService.processText(
            selectedText, config: config, origin: .shortcut(capture: capture),
            task: task
        ) { fullContent, _, record in
            let style = defaultVariant()
            let deliver = {
                self.deliver(fullContent, style: style, task: task, record: record)
            }
            if Thread.isMainThread {
                deliver()
            } else {
                DispatchQueue.main.async(execute: deliver)
            }
        }
    }

    private func deliver(
        _ fullContent: String?, style: String, task: RewriteTask, record: RequestRecordHandle?
    ) {
        guard task.runId == runIdentifier else { return }
        guard let fullContent, let variant = self.llmService.pasteableVariant(
            from: fullContent,
            variant: style
        ) else {
            if fullContent != nil {
                // The service finished this record without an error.
                record?.setError(LLMResponseFailure.emptyRewrite.message)
            }
            self.handleRewriteFailure(task.failure ?? .unknown)
            return
        }

        var processingContext = VariantHandler.ProcessingContext(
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
            log: misn ? { _ in } : self.appLog.log
        )

        processingContext.isCurrent = { [weak self] in
            self != nil && self?.runIdentifier == task.runId
        }
        // Only then, our window must not get in the way of the paste. And
        // without a paste the window has more important news.
        processingContext.onPasted = { [weak self] in
            guard let warning = task.screenshotWarning else { return }
            self?.methodChannelHandler?.sendScreenshotSkipped(warning)
        }
        variantHandler.handleProcessingResult(processingContext)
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
        guard !misn else { return }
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
        if !misn { appLog.log("Variants generated (length: \(content.count))") }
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
        // undo. It arrives on the main queue, which owns the record.
        if let pastedText = pastedText, let bundleId = bundleId {
            lastPaste = (text: pastedText, bundleId: bundleId)
        }
        methodChannelHandler?.sendSuccess()
        // `updateState(.success)` already schedules auto-dismiss; do not hide here.
    }
}

// MARK: - The route of a run

private extension ShortcutHandler {
    /// The last run would paste through the same clipboard that now takes the
    /// next text. Call it only when nothing keeps the new run from starting.
    func takePlaceOfLastRun(provider: String?) {
        guard let bridge = methodChannelHandler, let account = bridge.accountSession else {
            if rewrites.cancelShortcutRun() { isEndOwed = true }
            return
        }
        stopShortcutRun()
        var route: [String: Any] = [
            "runId": UUID().uuidString,
            "generation": MainActor.assumeIsolated { account.generation },
            "mode": MainActor.assumeIsolated { account.mode.rawValue }
        ]
        route["provider"] = provider
        bridge.startShortcut(route)
    }

    func startHostedShortcut(_ text: String, target: HostedFocus?) {
        guard let bridge = methodChannelHandler, let session = bridge.accountSession else { return }
        bridge.sendTextCaptured(text)
        let task = rewrites.start(isFromShortcut: true)
        task.runId = runIdentifier
        task.appBundleId = target?.bundle
        MainActor.assumeIsolated {
            session.rewrite(text: text, task: task) { [weak self] result in
                guard let self, task.finish() else { return }
                switch result {
                case .success(let content):
                    // Unknown ownership never authorizes a system paste.
                    guard task.runId == self.runIdentifier else { return }
                    guard let target, let window = target.window,
                          let current = self.hostedFocus(target.bundle),
                          current.bundle == target.bundle,
                          let focused = current.window, CFEqual(window, focused) else {
                        bridge.sendVariantsGenerated(content)
                        bridge.sendStatus("window_changed")
                        self.statusBubble.updateState(.cancelled)
                        return
                    }
                    let style = bridge.getDefaultVariant()
                    self.deliver(content, style: style, task: task, record: nil)
                case .failure(.failed(let failure)):
                    self.handleRewriteFailure(failure)
                case .failure(.cancelled):
                    bridge.sendRewriteStopped()
                }
            }
        }
    }
}

// MARK: - ShortcutActionHandler

extension ShortcutHandler: ShortcutActionHandler {
    func performCorrection() {
        guard let bridge = methodChannelHandler else { return }
        if let account = bridge.accountSession {
            let allowed = MainActor.assumeIsolated { account.canStart }
            guard allowed else {
                report(RewriteFailure(reason: .setup, message: ""))
                return
            }
        }
        let config = misn ? nil : bridge.rewriteConfiguration()
        captureAndProcessText(config: config) {
            askForSetup(RewriteFailure(
                reason: .setup, message: config?.setupError ?? ""
            ))
        }
    }

    func captureContext(replace: Bool) {
        if let account = methodChannelHandler?.accountSession {
            guard MainActor.assumeIsolated({ account.mode == .byok && account.canStart }) else { return }
        }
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
