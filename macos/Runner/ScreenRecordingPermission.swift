import CoreGraphics
import Foundation

enum ScreenRecordingPermissionStatus: String {
    case granted
    case manualGrantRequired
    case unsupported

    var channelResponse: [String: String] {
        ["status": rawValue]
    }
}

struct ScreenRecordingPermissionProbe {
    let isSupported: () -> Bool
    let preflight: () -> Bool
}

struct ScreenRecordingPermission {
    static func check(
        for mode: ScreenshotContextMode
    ) -> ScreenRecordingPermissionStatus {
        check(
            for: mode,
            probe: liveProbe
        )
    }

    static func check(
        for mode: ScreenshotContextMode,
        probe: ScreenRecordingPermissionProbe
    ) -> ScreenRecordingPermissionStatus {
        guard mode != .off else {
            return .granted
        }
        guard probe.isSupported() else {
            return .unsupported
        }
        return probe.preflight() ? .granted : .manualGrantRequired
    }

    /// Never call `CGRequestScreenCaptureAccess` in this app. It runs once per
    /// process and stores its answer, and from then on this returns that answer
    /// until the app quits, so a permission given afterwards is not seen. The
    /// user adds the app to the list with the guide instead.
    static func hasAccess() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    private static var liveProbe: ScreenRecordingPermissionProbe {
        ScreenRecordingPermissionProbe(
            isSupported: {
                if #available(macOS 14.0, *) {
                    return true
                }
                return false
            },
            preflight: CGPreflightScreenCaptureAccess
        )
    }
}
