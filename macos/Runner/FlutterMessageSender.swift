import FlutterMacOS

/// Helper for sending messages to Flutter via method channel
class FlutterMessageSender {
    private let appLog = AppLog(category: "FlutterMessageSender")
    private let channel: FlutterMethodChannel

    init(channel: FlutterMethodChannel) {
        self.channel = channel
    }

    func sendStatus(_ status: String) {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onStatusChanged", arguments: status)
        }
    }

    func sendTextCaptured(_ text: String) {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onTextCaptured", arguments: text)
        }
    }

    func sendVariantsGenerated(_ content: String) {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onVariantsGenerated", arguments: content)
        }
    }

    func sendStoreContext(text: String, replace: Bool) {
        let args: [String: Any] = ["text": text, "replace": replace]
        DispatchQueue.main.async {
            self.channel.invokeMethod("storeContext", arguments: args)
        }
    }

    /// The user has taken another style in the bubble.
    func sendStyleTaken(_ style: String, isReplaced: Bool) {
        let args: [String: Any] = ["variant": style, "replaced": isReplaced]
        DispatchQueue.main.async {
            self.channel.invokeMethod("onStyleTaken", arguments: args)
        }
    }

    /// A shortcut has brought no text.
    func sendRewriteFailed(_ failure: RewriteFailure) {
        DispatchQueue.main.async {
            self.channel.invokeMethod(
                "onRewriteFailed", arguments: failure.arguments
            )
        }
    }

    /// The window has stopped a run of the shortcut.
    func sendRewriteCancelled() {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onRewriteCancelled", arguments: nil)
        }
    }

    /// The model got no screenshot, but the rewrite has worked without it.
    func sendScreenshotSkipped(_ warning: ScreenshotCaptureWarning) {
        DispatchQueue.main.async {
            self.channel.invokeMethod(
                "onScreenshotSkipped", arguments: warning.rawValue
            )
        }
    }

    func sendSuccess() {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onSuccess", arguments: nil)
        }
    }

    func sendError(_ error: String) {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onError", arguments: error)
        }
    }

    func sendProviderAuthFailure(provider: String, message: String) {
        let args: [String: Any] = ["provider": provider, "message": message]
        DispatchQueue.main.async {
            self.channel.invokeMethod("onProviderAuthFailure", arguments: args)
        }
    }

    func sendNotEditable(_ reason: String) {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onNotEditable", arguments: reason)
        }
    }

    /// - Parameter place: `nil` opens the settings where they were left.
    func sendOpenSettings(at place: SettingsPlace?) {
        appLog.log("sendOpenSettings() called")
        DispatchQueue.main.async {
            self.appLog.log("invoking 'openSettings' on channel")
            self.channel.invokeMethod(
                "openSettings", arguments: place?.rawValue
            )
            self.appLog.log("'openSettings' invoked")
        }
    }

    func sendTimingData(model: String, seconds: Double) {
        appLog.log("sendTimingData - model: \(model), seconds: \(seconds)")
        let args: [String: Any] = ["model": model, "seconds": seconds]
        DispatchQueue.main.async {
            self.channel.invokeMethod("onTimingData", arguments: args)
        }
    }

    /// The user has turned "Reduce motion" of macOS on or off.
    func sendReduceMotion(_ isReduced: Bool) {
        DispatchQueue.main.async {
            self.channel.invokeMethod(
                "onReduceMotionChanged", arguments: isReduced
            )
        }
    }
}
