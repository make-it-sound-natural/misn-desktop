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
    /// missing, the guide helps with that. macOS shows no alert. There is one
    /// guide at a time: a new one takes the place of the open one.
    func handleShowPermissionGuide(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let permission = GuidedPermission(arguments: call.arguments) else {
            result(Self.unknownPermission)
            return
        }
        let hasAccess = permissionAccess(permission)
        if !hasAccess {
            permissionGuide?.close()
            let guide = PermissionGuideController(
                permission: permission,
                text: PermissionGuideText(arguments: call.arguments),
                hasAccess: { [weak self] in self?.permissionAccess(permission) ?? false },
                scheduleTimer: scheduleGuideTimer,
                present: presentPermissionGuide,
                onGranted: { [weak self] in
                    // Dart may wait with a screenshot mode, or show a page that
                    // says that Accessibility is missing.
                    switch permission {
                    case .screenRecording: self?.sendScreenRecordingGranted()
                    case .accessibility: self?.sendAccessibilityGranted()
                    }
                },
                onClose: { [weak self] in self?.permissionGuide = nil },
                onDismiss: { [weak self] in self?.sendPermissionGuideDismissed() }
            )
            permissionGuide = guide
            guide.show()
        }
        result(hasAccess)
    }

    /// Closes the guide for the named permission. A guide for another one stays.
    func handleClosePermissionGuide(
        _ call: FlutterMethodCall,
        result: @escaping FlutterResult
    ) {
        guard let permission = GuidedPermission(arguments: call.arguments) else {
            result(Self.unknownPermission)
            return
        }
        if permissionGuide?.permission == permission {
            permissionGuide?.close()
        }
        result(nil)
    }

    private static var unknownPermission: FlutterError {
        FlutterError(code: "INVALID_ARGUMENT", message: "Unknown permission", details: nil)
    }
}
