import Cocoa
import FlutterMacOS

extension MethodChannelHandler {
    func handleCheckAccessibilityPermissions(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        result(AccessibilityPermissionProbe.status(prompt: false))
    }

    /// Answers at once, before the user can give the permission. While it is
    /// missing, the guide helps with that. macOS shows no alert.
    func handleRequestAccessibilityPermission(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        let isTrusted = AccessibilityPermissionProbe.status(prompt: false)
        if !isTrusted {
            accessibilityGuide?.close()
            let guide = AccessibilityPermissionGuideController(
                text: AccessibilityPermissionGuideText(arguments: call.arguments),
                onClose: { [weak self] in self?.accessibilityGuide = nil }
            )
            accessibilityGuide = guide
            guide.show()
        }
        result(isTrusted)
    }
}
