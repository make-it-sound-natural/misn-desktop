import FlutterMacOS

/// Helper for sending messages to Flutter via method channel
class FlutterMessageSender {
    private let appLog = AppLog(category: "FlutterMessageSender")
    private let channel: FlutterMethodChannel

    init(channel: FlutterMethodChannel) {
        self.channel = channel
    }

    var run: [String: Any]?

    /// Snapshot the route before enqueueing the message. Never consult the
    /// next run when delivering a delayed notification.
    private func emit(_ method: String, _ value: Any?, ofRun: Bool = true) {
        var payload = ofRun ? run : nil
        if let fields = value as? [String: Any] {
            payload?.merge(fields) { original, _ in original }
        } else {
            payload?["value"] = value
        }
        let arguments: Any? = payload ?? value
        DispatchQueue.main.async {
            self.channel.invokeMethod(method, arguments: arguments)
        }
    }

    func sendShortcutStarted() {
        emit("onShortcutStarted", nil)
    }

    func sendStatus(_ status: String) {
        emit("onStatusChanged", status)
    }

    func sendTextCaptured(_ text: String) {
        emit("onTextCaptured", text)
    }

    func sendVariantsGenerated(_ content: String) {
        emit("onVariantsGenerated", content)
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
        emit("onStyleTaken", args)
    }

    /// The guide has seen that macOS gives Screen Recording now.
    func sendScreenRecordingGranted() {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onScreenRecordingGranted", arguments: nil)
        }
    }

    /// The guide has seen that macOS gives Accessibility now.
    func sendAccessibilityGranted() {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onAccessibilityGranted", arguments: nil)
        }
    }

    /// The user has closed the guide before macOS gave the permission.
    func sendPermissionGuideDismissed() {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onPermissionGuideDismissed", arguments: nil)
        }
    }

    /// A shortcut has brought no text.
    ///
    /// - Parameter ofRun: Whether the current run has failed. A shortcut that
    ///   could not start one says nothing of it, or Dart would take it for over.
    func sendRewriteFailed(_ failure: RewriteFailure, ofRun: Bool) {
        emit("onRewriteFailed", failure.arguments, ofRun: ofRun)
    }

    /// A run of the shortcut is over and has brought no text. The reason of a
    /// failure follows when the window comes to the front.
    func sendRewriteStopped() {
        emit("onRewriteStopped", nil)
    }

    /// The model got no screenshot, but the rewrite has worked without it.
    func sendScreenshotSkipped(_ warning: ScreenshotCaptureWarning) {
        emit("onScreenshotSkipped", warning.rawValue)
    }

    func sendSuccess() {
        emit("onSuccess", nil)
    }

    func sendNotEditable(_ reason: String) {
        DispatchQueue.main.async {
            self.channel.invokeMethod("onNotEditable", arguments: reason)
        }
    }

    func sendOpenSettings() {
        appLog.log("sendOpenSettings() called")
        DispatchQueue.main.async {
            self.appLog.log("invoking 'openSettings' on channel")
            self.channel.invokeMethod("openSettings", arguments: nil)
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
