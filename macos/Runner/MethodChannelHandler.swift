import Cocoa
import FlutterMacOS

struct AccessibilityPermissionProbe {
    static func status(
        prompt: Bool,
        isTrusted: (Bool) -> Bool = AccessibilityPermissionProbe.liveStatus
    ) -> Bool {
        isTrusted(prompt)
    }

    private static func liveStatus(prompt: Bool) -> Bool {
        if !prompt {
            return AXIsProcessTrusted()
        }

        let options = [
            kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true
        ] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }
}

class MethodChannelHandler {
    let appLog = AppLog(category: "MethodChannelHandler")
    let diagnosticsSettings: DiagnosticsSettings
    let requestRecorder: RequestRecorder
    let logFileSink: LogFileSink
    private(set) var accountSession: HostedSession?
    var cancelRoute: (() -> Void)?
    var currentRun: [String: Any]? {
        get { messageSender.run }
        set { messageSender.run = newValue }
    }

    func startShortcut(_ route: [String: Any]) {
        currentRun = route
        messageSender.sendShortcutStarted()
    }

    @MainActor
    func useAccount(_ session: HostedSession) {
        accountSession = session
        session.beforeChange = { [weak self] in
            self?.cancelRoute?()
            self?.currentRun = nil
        }
    }

    @MainActor lazy var hosted: HostedSession = {
        let session = HostedSession()
        session.onChange = { [weak self] snapshot in
            self?.channel.invokeMethod("accountChanged", arguments: snapshot)
        }
        useAccount(session)
        return session
    }()
    private var channel: FlutterMethodChannel
    private var messageSender: FlutterMessageSender
    private var provider: String = AppDefaults.apiProvider
    private var apiKey: String = AppDefaults.apiKey
    private var openRouterApiKey: String = AppDefaults.apiKey
    var anthropicApiKey: String = AppDefaults.apiKey
    private var customProviderApiKeys: [String: String] = [:]
    /// By provider, as the keys are: a key must never go to the address of
    /// another one.
    private var customProviderBaseUrls: [String: String] = [:]
    private var context: String = AppDefaults.context
    var reasoningEffort = AppDefaults.reasoningEffort
    var requestSpeed = AppDefaults.requestSpeed
    var model: String = ""
    private var defaultVariant: String = AppDefaults.variant
    private var customPrompt: String = ""
    private var targetProfileId: String = "americanEnglish"
    private var targetProfileInstruction: String = "Rewrite in natural American English."
    private var targetProfileSelectionRequired: Bool = true
    private var screenshotContextMode: ScreenshotContextMode = .off
    var accessibilityContextMode: AccessibilityContextMode = .off
    private let keychain = KeychainService.shared
    var keyboardDiagnostics: KeyboardInputDiagnostics?
    private var motionObserver: ReduceMotionObserver?
    var bubbleTexts = BubbleTexts()

    // Delegate or callback to ShortcutHandler
    var onRegisterShortcut: (() -> Void)?
    var onReplaceText: ((String, @escaping (Bool) -> Void) -> Void)?
    var onGenerateVariants: ((String, @escaping (Result<String, RewriteEnd>) -> Void) -> Void)?
    var onCancelRewrite: (() -> Void)?
    var onUpdateCorrectionShortcut: ((String) -> Void)?
    var onUpdateReplaceShortcut: ((String) -> Void)?
    var onUpdateAppendShortcut: ((String) -> Void)?
    var onValidateShortcut: ((String, @escaping (Bool, ShortcutOwner?) -> Void) -> Void)?
    var onDisableShortcuts: (() -> Void)?
    var onEnableShortcuts: (() -> Void)?
    var onBringToForeground: (() -> Void)?

    init(
        binaryMessenger: FlutterBinaryMessenger,
        diagnosticsSettings: DiagnosticsSettings,
        requestRecorder: RequestRecorder,
        logFileSink: LogFileSink
    ) {
        self.diagnosticsSettings = diagnosticsSettings
        self.requestRecorder = requestRecorder
        self.logFileSink = logFileSink
        channel = FlutterMethodChannel(
            name: "com.makeitsoundnatural/shortcut",
            binaryMessenger: binaryMessenger
        )
        messageSender = FlutterMessageSender(channel: channel)
        motionObserver = ReduceMotionObserver(onChange: messageSender.sendReduceMotion)
        setupMethodCallHandler()
    }

    static func customProviderKeychainAccount(provider: String) -> String? {
        let sanitized = provider
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(
                of: "[^a-z0-9-]+",
                with: "-",
                options: .regularExpression
            )
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        guard !sanitized.isEmpty else {
            return nil
        }
        return "custom_provider_api_key_\(sanitized)"
    }

    private lazy var methodHandlers: [String: (FlutterMethodCall, @escaping FlutterResult) -> Void] = [
        "registerShortcut": handleRegisterShortcut,
        "replaceTextInOriginalApp": handleReplaceText,
        "generateVariants": handleGenerateVariants,
        "cancelRewrite": handleCancelRewrite,
        "checkAccessibilityPermissions": handleCheckAccessibilityPermissions,
        "requestAccessibilityPermission": handleRequestAccessibilityPermission,
        "setProvider": handleSetProvider,
        "storeApiKey": handleStoreApiKey,
        "getStoredApiKey": handleGetStoredApiKey,
        "storeOpenRouterApiKey": handleStoreOpenRouterApiKey,
        "getStoredOpenRouterApiKey": handleGetStoredOpenRouterApiKey,
        "storeAnthropicApiKey": handleStoreAnthropicApiKey,
        "getStoredAnthropicApiKey": handleGetStoredAnthropicApiKey,
        "setCustomProviderConfig": handleSetCustomProviderConfig,
        "storeCustomProviderApiKey": handleStoreCustomProviderApiKey,
        "getStoredCustomProviderApiKey": handleGetStoredCustomProviderApiKey,
        "deleteStoredCustomProviderApiKey": handleDeleteStoredCustomProviderApiKey,
        "setContext": handleSetContext,
        "setModel": handleSetModel,
        "setReasoningEffort": handleSetReasoningEffort,
        "setRequestSpeed": handleSetRequestSpeed,
        "setDefaultVariant": handleSetDefaultVariant,
        "setCustomPrompt": handleSetCustomPrompt,
        "setTargetProfile": handleSetTargetProfile,
        "setScreenshotContextMode": handleSetScreenshotContextMode,
        "setAccessibilityContextMode": handleSetAccessibilityContextMode,
        "checkScreenRecordingPermission":
            handleCheckScreenRecordingPermission,
        "requestScreenRecordingPermission":
            handleRequestScreenRecordingPermission,
        "presentScreenRecordingPermissionGuide":
            handlePresentScreenRecordingPermissionGuide,
        "bringToForeground": handleBringToForeground,
        "getReduceMotion": handleGetReduceMotion,
        "setAppearance": handleSetAppearance,
        "setBubbleTexts": handleSetBubbleTexts,
        "updateShortcut": handleUpdateShortcut,
        "updateReplaceShortcut": handleUpdateReplaceShortcut,
        "updateAppendShortcut": handleUpdateAppendShortcut,
        "validateShortcut": handleValidateShortcut,
        "getKeyNames": { _, result in result(KeyCodeMapper.names()) },
        "disableShortcuts": handleDisableShortcuts,
        "enableShortcuts": handleEnableShortcuts,
        "getDefaultPrompt": handleGetDefaultPrompt,
        "getDiagnosticsEnabled": handleGetDiagnosticsEnabled,
        "setDiagnosticsEnabled": handleSetDiagnosticsEnabled,
        "showDiagnosticsFolder": handleShowDiagnosticsFolder,
        "hasDiagnostics": handleHasDiagnostics,
        "deleteDiagnostics": handleDeleteDiagnostics,
        "appendLog": handleAppendLog,
        "acknowledgeKeyEvents": handleAcknowledgeKeyEvents,
        "reportTextInputStall": handleReportTextInputStall,
        // Update-related methods
        "checkForUpdates": handleCheckForUpdates,
        "getAppVersion": handleGetAppVersion,
        "getLastUpdateCheck": handleGetLastUpdateCheck,
        "getAutomaticUpdateChecks": handleGetAutomaticUpdateChecks,
        "setAutomaticUpdateChecks": handleSetAutomaticUpdateChecks
    ]

    private func setupMethodCallHandler() {
        channel.setMethodCallHandler { [weak self] (call, result) in
            guard let self = self else { return }

            if let command = HostedCommand(rawValue: call.method) {
                Task { @MainActor in
                    await self.handleHosted(command, arguments: call.arguments, result: result)
                }
            } else if let handler = self.methodHandlers[call.method] {
                handler(call, result)
            } else {
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func handleRegisterShortcut(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        onRegisterShortcut?()
        result(nil)
    }

    private func handleReplaceText(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let text = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Text must be a string", details: nil))
            return
        }
        guard let replace = onReplaceText else {
            result(false)
            return
        }
        // Reports whether the text actually reached the other app, so the UI
        // can say "copied" instead of claiming a replacement that was
        // skipped.
        replace(text) { replaced in
            result(replaced)
        }
    }

    private func handleCheckAccessibilityPermissions(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        result(AccessibilityPermissionProbe.status(prompt: false))
    }

    private func handleRequestAccessibilityPermission(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        result(AccessibilityPermissionProbe.status(prompt: true))
    }

    private func handleSetProvider(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let prov = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Provider must be a string", details: nil))
            return
        }
        appLog.log("setProvider called with: \(prov)")
        provider = prov
        result(nil)
    }

    private func handleStoreApiKey(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        storeKeychainValue(
            call,
            result: result,
            account: "openai_api_key",
            invalidMessage: "API Key must be a string"
        ) { [weak self] value in
            self?.apiKey = value
        }
    }

    private func handleGetStoredApiKey(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        readKeychainValue(result: result, account: "openai_api_key") { [weak self] value in
            self?.apiKey = value
        }
    }

    private func handleStoreOpenRouterApiKey(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        storeKeychainValue(
            call,
            result: result,
            account: "openrouter_api_key",
            invalidMessage: "OpenRouter API Key must be a string"
        ) { [weak self] value in
            self?.openRouterApiKey = value
        }
    }

    private func handleGetStoredOpenRouterApiKey(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        readKeychainValue(result: result, account: "openrouter_api_key") { [weak self] value in
            self?.openRouterApiKey = value
        }
    }

    private func handleSetCustomProviderConfig(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let args = customProviderArguments(call, result: result) else {
            return
        }
        customProviderBaseUrls[args.provider] = args.baseUrl
        result(nil)
    }

    /// Takes a key that has been saved. A new address comes with it, so no
    /// rewrite can send the key of one address to the other one.
    func keepCustomProvider(_ provider: String, apiKey: String, baseUrl: String?) {
        customProviderApiKeys[provider] = apiKey
        if let baseUrl { customProviderBaseUrls[provider] = baseUrl }
    }

    private func handleStoreCustomProviderApiKey(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let args = customProviderArguments(call, result: result) else {
            return
        }
        guard let apiKey = args.apiKey else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Custom provider API Key must be a string",
                details: nil
            ))
            return
        }
        #if DEBUG
        UserDefaults.standard.set(
            apiKey,
            forKey: devSecretKey(account: args.keychainAccount)
        )
        keepCustomProvider(args.provider, apiKey: apiKey, baseUrl: args.baseUrl)
        result(nil)
        #else
        do {
            try keychain.write(apiKey, account: args.keychainAccount)
            keepCustomProvider(args.provider, apiKey: apiKey, baseUrl: args.baseUrl)
            result(nil)
        } catch {
            result(FlutterError(
                code: "KEYCHAIN_ERROR",
                message: "Failed to store secret",
                details: "\(error)"
            ))
        }
        #endif
    }

    private func handleGetStoredCustomProviderApiKey(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let args = customProviderArguments(call, result: result) else {
            return
        }
        readKeychainValue(result: result, account: args.keychainAccount) { [weak self] value in
            self?.customProviderApiKeys[args.provider] = value
        }
    }

    private func handleDeleteStoredCustomProviderApiKey(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let args = customProviderArguments(call, result: result) else {
            return
        }
        #if DEBUG
        UserDefaults.standard.removeObject(
            forKey: devSecretKey(account: args.keychainAccount)
        )
        customProviderApiKeys.removeValue(forKey: args.provider)
        result(nil)
        #else
        do {
            try keychain.delete(account: args.keychainAccount)
            customProviderApiKeys.removeValue(forKey: args.provider)
            result(nil)
        } catch {
            result(FlutterError(
                code: "KEYCHAIN_ERROR",
                message: "Failed to delete secret",
                details: "\(error)"
            ))
        }
        #endif
    }

    private func handleSetContext(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let ctx = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Context must be a string", details: nil))
            return
        }
        context = ctx
        result(nil)
    }

    private func handleSetDefaultVariant(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let variant = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Variant must be a string", details: nil))
            return
        }
        appLog.log("setDefaultVariant called with: \(variant)")
        defaultVariant = variant
        result(nil)
    }

    private func handleSetCustomPrompt(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let prompt = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Prompt must be a string", details: nil))
            return
        }
        appLog.log("setCustomPrompt called (length: \(prompt.count))")
        customPrompt = prompt
        result(nil)
    }

    private func handleSetTargetProfile(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let data = call.arguments as? [String: Any] else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Target profile must be a map",
                details: nil
            ))
            return
        }

        targetProfileSelectionRequired = data["selectionRequired"] as? Bool ?? true
        targetProfileId = data["id"] as? String ?? "(none)"

        if let instruction = data["instruction"] as? String,
           !instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            targetProfileInstruction = instruction
        }

        appLog.log(
            "setTargetProfile id=\(targetProfileId), " +
            "selectionRequired=\(targetProfileSelectionRequired)"
        )

        result(nil)
    }

    private func handleSetScreenshotContextMode(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let value = call.arguments as? String else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Screenshot context mode must be a string",
                details: nil
            ))
            return
        }
        screenshotContextMode = ScreenshotContextMode.parse(value)
        result(nil)
    }

    private func handleCheckScreenRecordingPermission(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let value = call.arguments as? String else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Screenshot context mode must be a string",
                details: nil
            ))
            return
        }
        let mode = ScreenshotContextMode.parse(value)
        let status = ScreenRecordingPermission.check(for: mode)
        result(status.channelResponse)
    }

    private func handleRequestScreenRecordingPermission(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let value = call.arguments as? String else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Screenshot context mode must be a string",
                details: nil
            ))
            return
        }
        let mode = ScreenshotContextMode.parse(value)
        let status = ScreenRecordingPermission.request(for: mode)
        result(status.channelResponse)
    }

    private func handlePresentScreenRecordingPermissionGuide(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        ScreenRecordingPermissionGuideController.afterThisEvent {
            let guide = ScreenRecordingPermissionGuideController(
                text: ScreenRecordingPermissionGuideText(
                    arguments: call.arguments
                )
            )
            result(guide.presentModal())
        }
    }

    private func handleUpdateShortcut(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let shortcut = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Shortcut must be a string", details: nil))
            return
        }
        onUpdateCorrectionShortcut?(shortcut)
        result(nil)
    }

    private func handleUpdateReplaceShortcut(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let shortcut = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Shortcut must be a string", details: nil))
            return
        }
        onUpdateReplaceShortcut?(shortcut)
        result(nil)
    }

    private func handleUpdateAppendShortcut(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let shortcut = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Shortcut must be a string", details: nil))
            return
        }
        onUpdateAppendShortcut?(shortcut)
        result(nil)
    }

    private func handleValidateShortcut(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let shortcut = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Shortcut must be a string", details: nil))
            return
        }
        onValidateShortcut?(shortcut) { isValid, owner in
            let resultData: [String: Any] = [
                "isValid": isValid,
                "takenBy": owner?.rawValue ?? NSNull()
            ]
            result(resultData)
        }
    }

    private func handleDisableShortcuts(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        onDisableShortcuts?()
        result(nil)
    }

    private func handleEnableShortcuts(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        onEnableShortcuts?()
        result(nil)
    }

    private func handleGetDefaultPrompt(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        result(ShortcutHandler.defaultCustomizablePrompt)
    }
}

private extension MethodChannelHandler {
    struct CustomProviderChannelArguments {
        let provider: String
        let apiKey: String?
        let baseUrl: String?
        let keychainAccount: String
    }

    func customProviderArguments(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) -> CustomProviderChannelArguments? {
        guard let data = call.arguments as? [String: Any],
              let provider = data["provider"] as? String
        else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Custom provider must include provider",
                details: nil
            ))
            return nil
        }
        let normalizedProvider = provider.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let keychainAccount = Self.customProviderKeychainAccount(
            provider: normalizedProvider
        ) else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Custom provider must include provider",
                details: nil
            ))
            return nil
        }
        return CustomProviderChannelArguments(
            provider: normalizedProvider,
            apiKey: data["apiKey"] as? String,
            baseUrl: data["baseUrl"] as? String,
            keychainAccount: keychainAccount
        )
    }

    func devSecretKey(account: String) -> String {
        "dev_only_\(account)"
    }
}

extension MethodChannelHandler {
    func storeKeychainValue(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult,
        account: String,
        invalidMessage: String,
        updateMemory: (String) -> Void
    ) {
        guard let value = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: invalidMessage, details: nil))
            return
        }

        #if DEBUG
        UserDefaults.standard.set(value, forKey: devSecretKey(account: account))
        updateMemory(value)
        result(nil)
        #else
        do {
            try keychain.write(value, account: account)
            updateMemory(value)
            result(nil)
        } catch {
            result(FlutterError(
                code: "KEYCHAIN_ERROR",
                message: "Failed to store secret",
                details: "\(error)"
            ))
        }
        #endif
    }

    /// - Parameter updateMemory: Keeps the value, without white space around
    ///   it as Dart reads it. The Keychain can have been locked when the app has
    ///   started, and be open now.
    func readKeychainValue(
        result: @escaping FlutterResult,
        account: String,
        updateMemory: (String) -> Void
    ) {
        #if DEBUG
        let value = UserDefaults.standard.string(forKey: devSecretKey(account: account)) ?? ""
        updateMemory(value.trimmingCharacters(in: .whitespacesAndNewlines))
        result(value)
        #else
        if ProcessInfo.processInfo.environment[
            "XCTestConfigurationFilePath"
        ] != nil {
            result("")
            return
        }

        do {
            let value = try keychain.read(account: account)
            updateMemory(value.trimmingCharacters(in: .whitespacesAndNewlines))
            result(value)
        } catch {
            result(FlutterError(
                code: "KEYCHAIN_ERROR",
                message: "Failed to read secret",
                details: "\(error)"
            ))
        }
        #endif
    }
}

extension MethodChannelHandler {
    func getProvider() -> String {
        appLog.log("getProvider returning: \(provider)")
        return provider
    }
    func getApiKey() -> String { apiKey }
    func getOpenRouterApiKey() -> String { openRouterApiKey }
    func getCustomProviderApiKey(provider: String) -> String {
        customProviderApiKeys[provider] ?? ""
    }
    func getCustomProviderBaseUrl(provider: String) -> String {
        customProviderBaseUrls[provider] ?? ""
    }
    func getContext() -> String { context }
    func getDefaultVariant() -> String {
        appLog.log("getDefaultVariant returning: \(defaultVariant)")
        return defaultVariant
    }
    func getCustomPrompt() -> String { customPrompt }
    func getTargetProfileInstruction() -> String {
        appLog.log(
            "getTargetProfileInstruction returning id=\(targetProfileId)"
        )
        return targetProfileInstruction
    }
    func requiresTargetProfileSelection() -> Bool {
        appLog.log(
            "requiresTargetProfileSelection " +
            "returning: \(targetProfileSelectionRequired)"
        )
        return targetProfileSelectionRequired
    }

    func getScreenshotContextMode() -> ScreenshotContextMode {
        screenshotContextMode
    }
}

extension MethodChannelHandler {
    func sendStatus(_ status: String) { messageSender.sendStatus(status) }
    func sendTextCaptured(_ text: String) { messageSender.sendTextCaptured(text) }
    func sendVariantsGenerated(_ content: String) { messageSender.sendVariantsGenerated(content) }
    func sendStoreContext(text: String, replace: Bool) { messageSender.sendStoreContext(text: text, replace: replace) }
    func sendRewriteFailed(_ failure: RewriteFailure) { messageSender.sendRewriteFailed(failure) }
    func sendRewriteStopped() { messageSender.sendRewriteStopped() }
    func sendScreenshotSkipped(_ warning: ScreenshotCaptureWarning) {
        messageSender.sendScreenshotSkipped(warning)
    }
    func sendSuccess() { messageSender.sendSuccess() }
    func sendNotEditable(_ reason: String) { messageSender.sendNotEditable(reason) }
    func sendOpenSettings() { messageSender.sendOpenSettings() }
    func sendStyleTaken(_ style: String, isReplaced: Bool) {
        messageSender.sendStyleTaken(style, isReplaced: isReplaced)
    }
    func sendTimingData(model: String, seconds: Double) { messageSender.sendTimingData(model: model, seconds: seconds) }
}
