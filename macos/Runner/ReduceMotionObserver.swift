import Cocoa
import FlutterMacOS

/// Tells when the user turns "Reduce motion" of macOS on or off. Flutter for
/// macOS does not pass this setting on to Dart.
final class ReduceMotionObserver {
    static var isReduced: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private let center: NotificationCenter
    private var token: NSObjectProtocol?

    /// - Parameter onChange: Gets the new value. The notification comes for
    ///   some other settings of the display too, then the value is the old one.
    init(
        center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        isReduced: @escaping () -> Bool = { ReduceMotionObserver.isReduced },
        onChange: @escaping (Bool) -> Void
    ) {
        self.center = center
        token = center.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil,
            queue: .main
        ) { _ in onChange(isReduced()) }
    }

    deinit {
        if let token { center.removeObserver(token) }
    }
}

extension MethodChannelHandler {
    func handleGetReduceMotion(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        result(ReduceMotionObserver.isReduced)
    }
}
