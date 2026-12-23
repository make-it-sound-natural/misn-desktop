import Cocoa
import FlutterMacOS
import XCTest
@testable import Make_It_Sound_Natural

/// What the native side answers when Dart asks for something.
final class MethodChannelHandlerTests: XCTestCase {
    private let dart = DartSideStub()
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    private var bridge: MethodChannelHandler!
    private let savedTheme = UserDefaults.standard.string(forKey: LastTheme.key)

    override func setUp() {
        super.setUp()
        bridge = .forTests(dart: dart, directory: directory)
    }

    override func tearDown() {
        NSApp.appearance = nil
        // The tests share these settings with the app that is installed here.
        UserDefaults.standard.set(savedTheme, forKey: LastTheme.key)
        StatusBubble.shared.textScale = 1
        StatusBubble.shared.texts = BubbleTexts()
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    /// The answer of a method that replies at once.
    private func answer(to method: String, _ arguments: Any? = nil) -> Any? {
        var answer: Any?
        dart.call(method, arguments) { answer = $0 }
        return answer
    }

    private func write(_ name: String) throws {
        let file = directory.appendingPathComponent(name)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try Data("text".utf8).write(to: file)
    }

    // MARK: - Logs

    func testKnowsWhetherThereIsALogOrARecord() throws {
        XCTAssertEqual(answer(to: "hasDiagnostics") as? Bool, false)

        try write("app.1.log")
        XCTAssertEqual(answer(to: "hasDiagnostics") as? Bool, true)
    }

    func testARecordCountsButNotAFileOfFinder() throws {
        try write(".DS_Store")
        try write("requests/.DS_Store")
        XCTAssertEqual(answer(to: "hasDiagnostics") as? Bool, false)

        try write("requests/2026-12-23T10-00-00Z-shortcut.json")
        XCTAssertEqual(answer(to: "hasDiagnostics") as? Bool, true)
    }

    // MARK: - Look

    /// Flutter reads the theme of macOS from this setting. If the theme of the
    /// app changed it, "System" would stay what was chosen before.
    func testTheThemeOfTheAppLeavesTheThemeOfMacOSAlone() {
        let key = "AppleInterfaceStyle"
        let before = UserDefaults.standard.string(forKey: key)

        for (theme, name) in [
            ("light", NSAppearance.Name.aqua), ("dark", .darkAqua)
        ] {
            dart.call("setAppearance", ["theme": theme, "textScale": 1.25])

            XCTAssertEqual(NSApp.appearance?.name, name)
            XCTAssertEqual(UserDefaults.standard.string(forKey: key), before)
        }
        XCTAssertEqual(StatusBubble.shared.textScale, 1.25)

        dart.call("setAppearance", ["theme": "system", "textScale": 1.0])
        XCTAssertNil(NSApp.appearance)
    }

    func testTheNextStartKnowsTheThemeBeforeFlutterDoes() {
        for (theme, name) in [
            ("dark", NSAppearance.Name.darkAqua), ("light", .aqua)
        ] {
            dart.call("setAppearance", ["theme": theme, "textScale": 1.0])
            XCTAssertEqual(LastTheme.appearance()?.name, name)
        }
    }

    func testTheBubbleGetsItsWords() {
        dart.call("setBubbleTexts", ["Formal": "Formell", "offline": "Kein Netz"])

        XCTAssertEqual(bridge.bubbleTexts.styles[.formal], "Formell")
        XCTAssertEqual(StatusBubble.shared.texts.offline, "Kein Netz")
    }

    func testTellsWhetherTheUserWantsLessMotion() {
        XCTAssertEqual(
            answer(to: "getReduceMotion") as? Bool,
            ReduceMotionObserver.isReduced
        )
    }

    // MARK: - The window

    func testTheBubbleIsNotTheWindowOfTheApp() {
        let window = MainFlutterWindow(
            contentRect: .zero, styleMask: .titled, backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false

        XCTAssertNil(MethodChannelHandler.mainWindow(among: [StatusBubble.shared]))
        XCTAssertTrue(
            MethodChannelHandler.mainWindow(among: [StatusBubble.shared, window])
                === window
        )
    }
}
