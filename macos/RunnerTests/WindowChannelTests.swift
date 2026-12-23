import FlutterMacOS
import XCTest
@testable import Make_It_Sound_Natural

/// The calls of `lib/services/window_service.dart`.
final class WindowChannelTests: XCTestCase {
    private let window = SpyWindow()
    private let messenger = SilentMessenger()
    private lazy var dragger = WindowDragger(
        window: window,
        isButtonDown: { true },
        defaults: DoubleClickSettings(),
        endPress: { _ in }
    )
    private lazy var fader = WindowFader(window: window) { true }
    private lazy var channel = WindowChannel(messenger: messenger, dragger: dragger, fader: fader)

    private func call(_ method: String) -> Any? {
        var answer: Any?
        channel.handle(FlutterMethodCall(methodName: method, arguments: nil)) { answer = $0 }
        return answer
    }

    private func press(_ clickCount: Int) throws {
        let event = NSEvent.mouseEvent(
            with: .leftMouseDown, location: .zero, modifierFlags: [], timestamp: 1, windowNumber: 0,
            context: nil, eventNumber: 1, clickCount: clickCount, pressure: 1
        )
        dragger.remember(try XCTUnwrap(event))
    }

    func testListensOnTheNameThatDartUses() {
        _ = channel

        XCTAssertEqual(messenger.names, ["com.makeitsoundnatural/window"])
    }

    func testStartWindowDragMovesTheWindow() throws {
        try press(1)

        XCTAssertNil(call("startWindowDrag"))

        XCTAssertEqual(window.asked, ["drag"])
    }

    func testClickTitleBarTwiceIsADoubleClick() throws {
        try press(1)
        XCTAssertNil(call("clickTitleBar"))
        try press(2)
        XCTAssertNil(call("clickTitleBar"))

        XCTAssertEqual(window.asked, ["zoom"])
    }

    func testShowWindowShowsAWindowThatWaits() {
        fader.hold(atMost: 10)
        XCTAssertEqual(window.alphaValue, 0)

        XCTAssertNil(call("showWindow"))

        XCTAssertEqual(window.alphaValue, 1)
    }

    func testAnUnknownCallIsNotAnswered() {
        XCTAssertTrue(call("closeWindow") as? NSObject === FlutterMethodNotImplemented)
    }
}

/// Stands for the engine: notes the channels and sends nothing.
private final class SilentMessenger: NSObject, FlutterBinaryMessenger {
    private(set) var names: [String] = []

    func send(onChannel channel: String, message: Data?) {}

    func send(
        onChannel channel: String,
        message: Data?,
        binaryReply callback: FlutterBinaryReply? = nil
    ) {}

    func setMessageHandlerOnChannel(
        _ channel: String,
        binaryMessageHandler handler: FlutterBinaryMessageHandler? = nil
    ) -> FlutterBinaryMessengerConnection {
        if handler != nil { names.append(channel) }
        return 0
    }

    func cleanUpConnection(_ connection: FlutterBinaryMessengerConnection) {}
}
