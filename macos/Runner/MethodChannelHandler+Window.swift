import FlutterMacOS

// MARK: - Our own window
extension MethodChannelHandler {
    /// Shows the window, also when it was closed or lies in the Dock.
    func handleBringToForeground(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        appLog.log("bringToForeground called")
        DispatchQueue.main.async { [weak self] in self?.onBringToForeground?() }
        result(nil)
    }
}
