import FlutterMacOS
import XCTest
@testable import Make_It_Sound_Natural

/// Stands in for the Dart side of the method channel: remembers what the native
/// side sends and calls its methods. Nothing here needs a Flutter engine.
final class DartSideStub: NSObject, FlutterBinaryMessenger {
    private(set) var messages: [FlutterMethodCall] = []
    private var handler: FlutterBinaryMessageHandler?
    private let codec = FlutterStandardMethodCodec.sharedInstance()

    var names: [String] { messages.map(\.method) }

    func arguments(of name: String) -> Any? {
        messages.last { $0.method == name }?.arguments
    }

    /// Calls a native method as `ShortcutService` does.
    func call(
        _ method: String,
        _ arguments: Any? = nil,
        reply: @escaping (Any?) -> Void = { _ in }
    ) {
        let call = FlutterMethodCall(methodName: method, arguments: arguments)
        handler?(codec.encode(call)) { [codec] data in
            reply(data.flatMap(codec.decodeEnvelope))
        }
    }

    // MARK: - FlutterBinaryMessenger

    func send(onChannel channel: String, message: Data?) {
        if let message { messages.append(codec.decodeMethodCall(message)) }
    }

    func send(
        onChannel channel: String,
        message: Data?,
        binaryReply callback: FlutterBinaryReply? = nil
    ) {
        send(onChannel: channel, message: message)
        callback?(nil)
    }

    func setMessageHandlerOnChannel(
        _ channel: String,
        binaryMessageHandler handler: FlutterBinaryMessageHandler? = nil
    ) -> FlutterBinaryMessengerConnection {
        self.handler = handler
        return 1
    }

    func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}

extension MethodChannelHandler {
    /// A handler that talks to `dart` and keeps its files in `directory`.
    static func forTests(
        dart: DartSideStub,
        directory: URL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
    ) -> MethodChannelHandler {
        let settings = DiagnosticsSettings(
            environment: [:], isDebugBuild: false, rootDirectory: directory
        )
        return MethodChannelHandler(
            binaryMessenger: dart,
            diagnosticsSettings: settings,
            requestRecorder: RequestRecorder(settings: settings),
            logFileSink: LogFileSink(settings: settings)
        )
    }
}

extension XCTestCase {
    /// Lets the test find [key] where a debug build keeps it instead of the
    /// Keychain. The settings of a launch stand above the saved ones, so no test
    /// reads a key of the developer, and they are never saved.
    func putKey(_ key: String, account: String) {
        let domain = UserDefaults.argumentDomain
        let before = UserDefaults.standard.volatileDomain(forName: domain)
        var settings = before
        settings["dev_only_\(account)"] = key
        UserDefaults.standard.setVolatileDomain(settings, forName: domain)
        addTeardownBlock {
            UserDefaults.standard.setVolatileDomain(before, forName: domain)
        }
    }

    /// Lets the bubble think that it is on the screen. Whoever uses this Mac
    /// does not see it.
    func keepOffScreen(
        _ bubble: StatusBubble,
        onPresent: @escaping () -> Void = {}
    ) {
        let present = bubble.present
        bubble.present = onPresent
        addTeardownBlock { [unowned self] in
            // A queued terminal state can bring a hidden bubble back.
            drainMainQueue()
            bubble.hide()
            bubble.present = present
        }
    }

    /// Makes three rounds through the main queue. Work queued during
    /// the third round may still be waiting when this returns.
    func drainMainQueue() {
        for _ in 0..<3 {
            let isDrained = expectation(description: "the main queue is empty")
            DispatchQueue.main.async { isDrained.fulfill() }
            wait(for: [isDrained], timeout: 1)
        }
    }
}
