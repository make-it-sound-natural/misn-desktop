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
    private var channel: FlutterMethodChannel
    private var messageSender: FlutterMessageSender
    private var provider: String = AppDefaults.apiProvider
    private var apiKey: String = AppDefaults.apiKey
    private var openRouterApiKey: String = AppDefaults.apiKey
    var anthropicApiKey: String = AppDefaults.apiKey
    private var customProviderApiKeys: [String: String] = [:]
    private var customProviderBaseUrl: String = ""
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
    var bubbleTexts = BubbleTexts()

    // Delegate or callback to ShortcutHandler
    var onRegisterShortcut: (() -> Void)?
    var onReplaceText: ((String, @escaping (Bool) -> Void) -> Void)?
    var onGenerateVariants: ((String, @escaping (Result<String, RewriteFailure>) -> Void) -> Void)?
    var onCancelRewrite: (() -> Void)?
    var onUpdateCorrectionShortcut: ((String) -> Void)?
    var onUpdateReplaceShortcut: ((String) -> Void)?
    var onUpdateAppendShortcut: ((String) -> Void)?
    var onValidateShortcut: ((String, @escaping (Bool, String?) -> Void) -> Void)?
    var onDisableShortcuts: (() -> Void)?
    var onEnableShortcuts: (() -> Void)?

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
        "setApiKey": handleSetApiKey,
        "storeApiKey": handleStoreApiKey,
        "getStoredApiKey": handleGetStoredApiKey,
        "setOpenRouterApiKey": handleSetOpenRouterApiKey,
        "storeOpenRouterApiKey": handleStoreOpenRouterApiKey,
        "getStoredOpenRouterApiKey": handleGetStoredOpenRouterApiKey,
        "setAnthropicApiKey": handleSetAnthropicApiKey,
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
        "setAppearance": handleSetAppearance,
        "setBubbleTexts": handleSetBubbleTexts,
        "updateShortcut": handleUpdateShortcut,
        "updateReplaceShortcut": handleUpdateReplaceShortcut,
        "updateAppendShortcut": handleUpdateAppendShortcut,
        "validateShortcut": handleValidateShortcut,
        "disableShortcuts": handleDisableShortcuts,
        "enableShortcuts": handleEnableShortcuts,
        "getDefaultPrompt": handleGetDefaultPrompt,
        "getDiagnosticsEnabled": handleGetDiagnosticsEnabled,
        "setDiagnosticsEnabled": handleSetDiagnosticsEnabled,
        "showDiagnosticsFolder": handleShowDiagnosticsFolder,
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

            if let handler = self.methodHandlers[call.method] {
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

    private func handleGenerateVariants(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let text = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "Text must be a string", details: nil))
            return
        }
        onGenerateVariants?(text) { outcome in
            switch outcome {
            case .success(let fullContent):
                result(fullContent)
            case .failure(.failed(let message)):
                result(FlutterError(code: "API_ERROR", message: message, details: nil))
            case .failure(.cancelled):
                result(FlutterError(code: "CANCELLED", message: nil, details: nil))
            }
        }
    }

    private func handleCancelRewrite(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        onCancelRewrite?()
        result(nil)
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

    private func handleSetApiKey(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let key = call.arguments as? String else {
            result(FlutterError(code: "INVALID_ARGUMENT", message: "API Key must be a string", details: nil))
            return
        }
        apiKey = key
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
        readKeychainValue(result: result, account: "openai_api_key")
    }

    private func handleSetOpenRouterApiKey(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let key = call.arguments as? String else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "OpenRouter API Key must be a string",
                details: nil))
            return
        }
        openRouterApiKey = key
        result(nil)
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
        readKeychainValue(result: result, account: "openrouter_api_key")
    }

    private func handleSetCustomProviderConfig(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let args = customProviderArguments(call, result: result) else {
            return
        }
        customProviderBaseUrl = args.baseUrl ?? ""
        customProviderApiKeys[args.provider] = args.apiKey ?? ""
        result(nil)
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
        customProviderApiKeys[args.provider] = apiKey
        result(nil)
        #else
        do {
            try keychain.write(apiKey, account: args.keychainAccount)
            customProviderApiKeys[args.provider] = apiKey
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
        readKeychainValue(result: result, account: args.keychainAccount)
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
        DispatchQueue.main.async {
            let guide = ScreenRecordingPermissionGuideController(
                text: ScreenRecordingPermissionGuideText(
                    arguments: call.arguments
                )
            )
            result(guide.presentModal())
        }
    }

    private func handleBringToForeground(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        appLog.log("bringToForeground called")
        DispatchQueue.main.async { [appLog] in
            NSApp.activate(ignoringOtherApps: true)
            if let window = NSApp.mainWindow {
                window.makeKeyAndOrderFront(nil)
                appLog.log("Window brought to front")
            } else if let window = NSApp.windows.first {
                window.makeKeyAndOrderFront(nil)
                appLog.log("First window brought to front")
            } else {
                appLog.log("No window found")
            }
        }
        result(nil)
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
        onValidateShortcut?(shortcut) { isValid, conflict in
            let resultData: [String: Any] = [
                "isValid": isValid,
                "conflictName": conflict ?? NSNull()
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

    func readKeychainValue(result: @escaping FlutterResult, account: String) {
        #if DEBUG
        result(UserDefaults.standard.string(forKey: devSecretKey(account: account)) ?? "")
        #else
        if ProcessInfo.processInfo.environment[
            "XCTestConfigurationFilePath"
        ] != nil {
            result("")
            return
        }

        do {
            result(try keychain.read(account: account))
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
    func getCustomProviderBaseUrl() -> String { customProviderBaseUrl }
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
    func sendSuccess() { messageSender.sendSuccess() }
    func sendError(_ error: String) { messageSender.sendError(error) }
    func sendProviderAuthFailure(provider: String, message: String) {
        messageSender.sendProviderAuthFailure(provider: provider, message: message)
    }
    func sendNotEditable(_ reason: String) { messageSender.sendNotEditable(reason) }
    func sendOpenSettings() { messageSender.sendOpenSettings() }
    func sendStyleTaken(_ style: String, isReplaced: Bool) {
        messageSender.sendStyleTaken(style, isReplaced: isReplaced)
    }
    func sendTimingData(model: String, seconds: Double) { messageSender.sendTimingData(model: model, seconds: seconds) }
}
