import Carbon
import Cocoa
import FlutterMacOS
import XCTest
@testable import Make_It_Sound_Natural

/// What the native side answers when Dart asks for something.
final class MethodChannelHandlerTests: XCTestCase {
    private let dart = DartSideStub()
    private var timers = GuideTimers()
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

    // MARK: - Permission guide

    /// A guide that stays off the screen.
    private func openGuide(for permission: GuidedPermission) -> PermissionGuideController {
        let guide = PermissionGuideController(
            permission: permission,
            text: PermissionGuideText(arguments: nil),
            hasAccess: { false },
            settingsFrame: { nil },
            scheduleTimer: timers.register,
            present: { _ in },
            onClose: { [unowned self] in bridge.permissionGuide = nil }
        )
        guide.announce = { _ in }
        bridge.permissionGuide = guide
        guide.show()
        return guide
    }

    func testClosesOnlyTheGuideOfTheNamedPermission() {
        let guide = openGuide(for: .accessibility)

        _ = answer(to: "closePermissionGuide", ["permission": "screenRecording"])
        XCTAssertTrue(bridge.permissionGuide === guide)

        _ = answer(to: "closePermissionGuide", ["permission": "accessibility"])
        XCTAssertNil(bridge.permissionGuide)
    }

    /// Asks for the guide while macOS gives only `granted`.
    private func showGuide(
        for permission: GuidedPermission,
        granted: @escaping () -> Set<GuidedPermission> = { [] }
    ) -> Bool? {
        bridge.permissionAccess = { granted().contains($0) }
        timers = GuideTimers()
        bridge.scheduleGuideTimer = timers.register
        bridge.presentPermissionGuide = { _ in }
        let result = answer(to: "showPermissionGuide", ["permission": permission.rawValue])
        bridge.permissionGuide?.announce = { _ in }
        return result as? Bool
    }

    func testShowsOneGuideForAMissingPermission() {
        XCTAssertEqual(showGuide(for: .accessibility), false)
        let first = bridge.permissionGuide
        XCTAssertEqual(first?.permission, .accessibility)

        XCTAssertEqual(showGuide(for: .screenRecording), false)

        XCTAssertNil(first?.panel)
        XCTAssertEqual(bridge.permissionGuide?.permission, .screenRecording)
        bridge.permissionGuide?.close()

        XCTAssertEqual(showGuide(for: .accessibility, granted: { [.accessibility] }), true)
        XCTAssertNil(bridge.permissionGuide)
    }

    func testTellsDartWhichPermissionTheGuideHasSeen() throws {
        for (permission, message) in [
            (GuidedPermission.screenRecording, "onScreenRecordingGranted"),
            (.accessibility, "onAccessibilityGranted")
        ] {
            var granted: Set<GuidedPermission> = []
            XCTAssertEqual(showGuide(for: permission, granted: { granted }), false)
            let before = dart.names.count

            granted = [permission]
            try timers.checkAccess()
            XCTAssertNil(bridge.permissionGuide)
            drainMainQueue()

            XCTAssertEqual(Array(dart.names.dropFirst(before)), [message])
        }
    }

    func testRefusesAGuideForAnUnknownPermission() {
        for method in ["showPermissionGuide", "closePermissionGuide"] {
            let error = answer(to: method, ["permission": "camera"]) as? FlutterError

            XCTAssertEqual(error?.code, "INVALID_ARGUMENT", method)
        }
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

    /// What the start of the app does for a provider of the user.
    private func start(_ provider: String, address: String, key: String) {
        putKey(key, account: "custom_provider_api_key_\(provider)")
        dart.call("setCustomProviderConfig", ["provider": provider, "baseUrl": address])
        dart.call("getStoredCustomProviderApiKey", ["provider": provider])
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
            start(name, address: "https://\(name).test", key: "key-\(name)")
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
        start("a", address: "https://old.test", key: "key-a")

        dart.call("setCustomProviderConfig", ["provider": "a", "baseUrl": "https://new.test"])

        let configuration = bridge.rewriteConfiguration()
        XCTAssertEqual(configuration.customProviderBaseUrl, "https://new.test")
        XCTAssertEqual(configuration.activeApiKey, "key-a")
    }

    /// Storing a key would change the settings of the app that is installed
    /// here, so this is the step after it.
    func testANewKeyComesWithItsAddress() {
        dart.call("setProvider", "a")
        start("a", address: "https://old.test", key: "old-key")

        bridge.keepCustomProvider("a", apiKey: "new-key", baseUrl: "https://new.test")
        XCTAssertEqual(bridge.rewriteConfiguration().customProviderBaseUrl, "https://new.test")
        XCTAssertEqual(bridge.rewriteConfiguration().activeApiKey, "new-key")

        // The key alone was changed.
        bridge.keepCustomProvider("a", apiKey: "third-key", baseUrl: nil)
        XCTAssertEqual(bridge.rewriteConfiguration().customProviderBaseUrl, "https://new.test")
        XCTAssertEqual(bridge.rewriteConfiguration().activeApiKey, "third-key")
    }

    func testAnAddressIsNotTakenWithoutTheKeyThatIsMissing() {
        dart.call("setProvider", "a")
        start("a", address: "https://old.test", key: "old-key")

        let answer = answer(
            to: "storeCustomProviderApiKey",
            ["provider": "a", "baseUrl": "https://new.test"]
        )

        XCTAssertEqual((answer as? FlutterError)?.code, "INVALID_ARGUMENT")
        XCTAssertEqual(bridge.rewriteConfiguration().customProviderBaseUrl, "https://old.test")
        XCTAssertEqual(bridge.rewriteConfiguration().activeApiKey, "old-key")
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

    /// The controller of the window knows how to show it.
    func testDartCanBringTheWindowToTheFront() {
        var count = 0
        bridge.onBringToForeground = { count += 1 }

        _ = answer(to: "bringToForeground")
        drainMainQueue()

        XCTAssertEqual(count, 1)
    }
}
