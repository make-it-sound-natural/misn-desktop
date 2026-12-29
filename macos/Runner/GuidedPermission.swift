import Foundation

/// A permission that the user gives by putting the app into a list of System
/// Settings. Dart names it by the raw value.
enum GuidedPermission: String {
    case accessibility
    case screenRecording

    /// Whether macOS has given it. Asking shows no alert.
    var hasAccess: Bool {
        switch self {
        case .accessibility: return AccessibilityPermissionProbe.status(prompt: false)
        case .screenRecording: return ScreenRecordingPermission.hasAccess()
        }
    }

    /// The permission that the arguments of a channel call name.
    init?(arguments: Any?) {
        guard let name = (arguments as? [String: String])?["permission"] else { return nil }
        self.init(rawValue: name)
    }
}
