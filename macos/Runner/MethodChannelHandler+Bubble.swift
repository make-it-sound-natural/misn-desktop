import Cocoa
import FlutterMacOS

// MARK: - The parts that AppKit draws: how they look and what they say
extension MethodChannelHandler {

    func handleSetBubbleTexts(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        guard let values = call.arguments as? [String: Any] else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Bubble texts must be a map",
                details: nil
            ))
            return
        }
        bubbleTexts = BubbleTexts(values)
        StatusBubble.shared.texts = bubbleTexts
        result(nil)
    }

    /// The theme and the text size that the user has chosen in the app.
    func handleSetAppearance(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        let values = call.arguments as? [String: Any]
        guard let theme = values?["theme"] as? String,
              let scale = values?["textScale"] as? Double else {
            result(FlutterError(
                code: "INVALID_ARGUMENT",
                message: "Appearance needs a theme and a text scale",
                details: nil
            ))
            return
        }
        NSApp.appearance = Self.appearance(for: theme)
        LastTheme.keep(theme)
        StatusBubble.shared.textScale = CGFloat(scale)
        result(nil)
    }

    /// `nil` follows macOS.
    static func appearance(for theme: String) -> NSAppearance? {
        switch theme {
        case "light": return NSAppearance(named: .aqua)
        case "dark": return NSAppearance(named: .darkAqua)
        default: return nil
        }
    }
}
