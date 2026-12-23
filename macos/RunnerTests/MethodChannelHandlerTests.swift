import Carbon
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
    private let launchSettings = UserDefaults.standard
        .volatileDomain(forName: UserDefaults.argumentDomain)

    override func setUp() {
        super.setUp()
        bridge = .forTests(dart: dart, directory: directory)
    }

    override func tearDown() {
        NSApp.appearance = nil
        // The tests share these settings with the app that is installed here.
        UserDefaults.standard.set(savedTheme, forKey: LastTheme.key)
        UserDefaults.standard.setVolatileDomain(
            launchSettings,
            forName: UserDefaults.argumentDomain
        )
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

    // MARK: - Providers

    private let ownProvider = "test-\(UUID().uuidString.lowercased())"

    /// A debug build keeps keys in these settings instead of the Keychain. The
    /// settings of a launch stand above the saved ones, so no test reads a key
    /// of the developer, and they are never saved.
    private func putKey(_ key: String, account: String) {
        let domain = UserDefaults.argumentDomain
        var settings = UserDefaults.standard.volatileDomain(forName: domain)
        settings["dev_only_\(account)"] = key
        UserDefaults.standard.setVolatileDomain(settings, forName: domain)
    }

    /// The Keychain can have been locked when the app has started. Dart reads
    /// the keys again later, and then the shortcuts need them as well.
    func testKeepsAKeyThatDartReads() {
        for (provider, account, method) in [
            (AppDefaults.openAiProvider, "openai_api_key", "getStoredApiKey"),
            (AppDefaults.openRouterProvider, "openrouter_api_key", "getStoredOpenRouterApiKey"),
            (AppDefaults.anthropicProvider, "anthropic_api_key", "getStoredAnthropicApiKey")
        ] {
            putKey("\(provider)-key", account: account)
            dart.call("setProvider", provider)
            XCTAssertEqual(bridge.rewriteConfiguration().activeApiKey, "")

            XCTAssertEqual(answer(to: method) as? String, "\(provider)-key")
            XCTAssertEqual(bridge.rewriteConfiguration().activeApiKey, "\(provider)-key")
        }
    }

    func testKeepsTheKeyOfAnOwnProviderAsDartReadsIt() {
        putKey(" own-key\n", account: "custom_provider_api_key_\(ownProvider)")
        dart.call("setProvider", ownProvider)

        _ = answer(to: "getStoredCustomProviderApiKey", ["provider": ownProvider])

        XCTAssertEqual(bridge.rewriteConfiguration().activeApiKey, "own-key")
    }

    /// The key of one provider must never reach the server of another one.
    func testTheAddressAndTheKeyBelongToOneProvider() {
        func address() -> String? { bridge.rewriteConfiguration().customProviderBaseUrl }
        func key() -> String { bridge.rewriteConfiguration().activeApiKey }
        for name in ["a", "b"] {
            dart.call("setCustomProviderConfig", [
                "provider": name, "baseUrl": "https://\(name).test", "apiKey": "key-\(name)"
            ])
        }

        dart.call("setProvider", "a")
        XCTAssertEqual(address(), "https://a.test")
        XCTAssertEqual(key(), "key-a")

        dart.call("setProvider", "never-heard-of")
        XCTAssertEqual(address(), "")
        XCTAssertEqual(key(), "")
    }

    func testANewAddressLeavesTheKey() {
        dart.call("setProvider", "a")
        dart.call("setCustomProviderConfig", [
            "provider": "a", "baseUrl": "https://old.test", "apiKey": "key-a"
        ])

        dart.call("setCustomProviderConfig", ["provider": "a", "baseUrl": "https://new.test"])

        let configuration = bridge.rewriteConfiguration()
        XCTAssertEqual(configuration.customProviderBaseUrl, "https://new.test")
        XCTAssertEqual(configuration.activeApiKey, "key-a")
    }

    // MARK: - Shortcuts

    func testTellsTheNamesOfTheKeys() throws {
        let names = try XCTUnwrap(answer(to: "getKeyNames") as? [Int: String])

        XCTAssertEqual(names[kVK_Space], "space")
        XCTAssertEqual(names[kVK_LeftArrow], "arrow left")
        XCTAssertNil(names[kVK_Home])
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
