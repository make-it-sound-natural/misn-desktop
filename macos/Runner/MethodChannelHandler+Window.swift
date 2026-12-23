import Cocoa
import FlutterMacOS

// MARK: - Our own window
extension MethodChannelHandler {
    /// Shows the window, also when it was closed or lies in the Dock.
    func handleBringToForeground(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        appLog.log("bringToForeground called")
        DispatchQueue.main.async { [appLog] in
            guard let window = Self.mainWindow(among: NSApp.windows) else {
                appLog.log("No window found")
                return
            }
            if window.isMiniaturized { window.deminiaturize(nil) }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
            appLog.log("Window brought to front")
        }
        result(nil)
    }

    /// The bubble and the permission guide are windows of the app too.
    static func mainWindow(among windows: [NSWindow]) -> NSWindow? {
        windows.first { $0 is MainFlutterWindow }
    }
}
