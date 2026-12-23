import FlutterMacOS

/// What the page asks of the window around it. The Dart half is
/// `lib/services/window_service.dart`.
final class WindowChannel {
    static let name = "com.makeitsoundnatural/window"

    private let channel: FlutterMethodChannel
    private let dragger: WindowDragger
    private let fader: WindowFader

    init(messenger: FlutterBinaryMessenger, dragger: WindowDragger, fader: WindowFader) {
        channel = FlutterMethodChannel(name: Self.name, binaryMessenger: messenger)
        self.dragger = dragger
        self.fader = fader
        channel.setMethodCallHandler { [weak self] call, result in
            self?.handle(call, result: result)
        }
    }

    func handle(_ call: FlutterMethodCall, result: FlutterResult) {
        switch call.method {
        case "showWindow": fader.release()
        case "startWindowDrag": dragger.drag()
        case "clickTitleBar": dragger.click()
        default:
            result(FlutterMethodNotImplemented)
            return
        }
        result(nil)
    }
}
