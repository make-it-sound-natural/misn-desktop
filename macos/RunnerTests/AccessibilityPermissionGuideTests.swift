import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// The window from which the app is pulled into the Accessibility list. It
/// never comes to the screen here.
final class AccessibilityPermissionGuideTests: XCTestCase {
    private static let english: [String: String] = [
        "title": "Accessibility",
        "instruction": "Drag this app into the Accessibility list, then turn it on.",
        "oldEntry": """
        Already in the list and turned on? Select it, remove it with the − \
        button, then drag it in again.
        """,
        "stillMissing": "This app doesn't have access yet.",
        "checkAgain": "Check Again"
    ]
    private static let russian: [String: String] = [
        "title": "Универсальный доступ",
        "instruction": """
        Перетащите это приложение в список «Универсальный доступ», затем \
        включите его.
        """,
        "oldEntry": """
        Уже есть в списке и включено? Выделите его, удалите кнопкой − и \
        перетащите снова.
        """,
        "stillMissing": "У этого приложения пока нет доступа.",
        "checkAgain": "Проверить снова"
    ]
    private static let german: [String: String] = [
        "title": "Bedienungshilfen",
        "instruction": """
        Ziehe diese App in die Liste „Bedienungshilfen“ und aktiviere sie.
        """,
        "oldEntry": """
        Steht sie schon aktiviert in der Liste? Wähle sie aus, entferne sie \
        mit der Taste − und ziehe sie erneut hinein.
        """,
        "stillMissing": "Diese App hat noch keinen Zugriff.",
        "checkAgain": "Erneut prüfen"
    ]
    private static let french: [String: String] = [
        "title": "Accessibilité",
        "instruction": """
        Faites glisser cette app dans la liste Accessibilité, puis activez-la.
        """,
        "oldEntry": """
        Déjà dans la liste et activée\u{a0}? Sélectionnez-la, retirez-la avec \
        le bouton −, puis faites-la glisser à nouveau.
        """,
        "stillMissing": "Cette app n’a pas encore accès.",
        "checkAgain": "Vérifier à nouveau"
    ]
    private static let arabic: [String: String] = [
        "title": "تسهيلات الاستخدام",
        "instruction": "اسحب هذا التطبيق إلى قائمة تسهيلات الاستخدام، ثم فعّله.",
        "oldEntry": """
        هل هو موجود في القائمة ومفعّل بالفعل؟ حدّده وأزِله بالزر −، ثم اسحبه \
        إليها من جديد.
        """,
        "stillMissing": "ليس لدى هذا التطبيق إذن الوصول بعد.",
        "checkAgain": "تحقق مرة أخرى"
    ]
    private static let texts = [
        "en": english, "ru": russian, "de": german, "fr": french, "ar": arabic
    ]
    /// The smallest, the usual and the biggest text size of the settings.
    private static let scales: [CGFloat] = [12 / 14, 1, 20 / 14]

    /// An app outside Applications, as a build of its own is.
    private let appURL = URL(fileURLWithPath: "/Users/someone/builds/MISN New Design.app")
    private let notifications = NotificationCenter()
    private var hasAccess = false
    private var checks = 0
    private var frames: [NSRect?] = []
    private var presented: [NSPanel] = []
    private var closings = 0
    private var controllers: [AccessibilityPermissionGuideController] = []

    override func setUp() {
        super.setUp()
        hasAccess = false
        checks = 0
        frames = []
        presented = []
        closings = 0
        controllers = []
    }

    override func tearDown() {
        controllers.forEach { $0.close() }
        super.tearDown()
    }

    private func makeView(
        _ arguments: [String: String] = english,
        scale: CGFloat = 1
    ) -> AccessibilityPermissionGuideView {
        AccessibilityPermissionGuideView(
            text: AccessibilityPermissionGuideText(arguments: arguments),
            appURL: appURL,
            scale: scale
        )
    }

    /// A guide that has not looked for anything yet. The intervals are short,
    /// or long enough that the test does not see the timer.
    private func show(
        accessInterval: TimeInterval = 60,
        placeInterval: TimeInterval = 60,
        placeLimit: TimeInterval = 600
    ) throws -> (AccessibilityPermissionGuideController, GuidePanel) {
        let controller = AccessibilityPermissionGuideController(
            text: AccessibilityPermissionGuideText(arguments: Self.english),
            appURL: appURL,
            hasAccess: { [unowned self] in
                checks += 1
                return hasAccess
            },
            settingsFrame: { [unowned self] in
                frames.isEmpty ? nil : frames.removeFirst()
            },
            settingsBundleIdentifier: Bundle.main.bundleIdentifier ?? "",
            notifications: notifications,
            timing: .init(
                placeInterval: placeInterval,
                placeLimit: placeLimit,
                accessInterval: accessInterval
            ),
            present: { [unowned self] in presented.append($0) },
            onClose: { [unowned self] in closings += 1 }
        )
        controllers.append(controller)
        controller.show()
        return (controller, try XCTUnwrap(controller.panel))
    }

    private func view(of panel: NSPanel) throws -> AccessibilityPermissionGuideView {
        try XCTUnwrap(panel.contentView as? AccessibilityPermissionGuideView)
    }

    /// The words that say that the permission is still missing.
    private func note(in view: NSView) throws -> NSView {
        try XCTUnwrap(view.subviews.first {
            $0.accessibilityValue() as? String == Self.english["stillMissing"]
        })
    }

    private func wait(_ time: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(time))
    }

    // MARK: - Places

    func testNothingOverlapsOrLeavesTheWindowInAnyLanguageAndSize() {
        for (language, arguments) in Self.texts {
            for scale in Self.scales {
                let view = makeView(arguments, scale: scale)
                let places = view.subviews.map { part -> NSRect in
                    guard let button = part as? PillButton else { return part.frame }
                    return button.convert(button.pill, to: view)
                }
                XCTAssertEqual(view.frame.width, 320)
                for (index, place) in places.enumerated() {
                    XCTAssertTrue(view.bounds.contains(place), "\(language) \(scale)")
                    for other in places[(index + 1)...] {
                        XCTAssertFalse(place.intersects(other), "\(language) \(scale)")
                    }
                }
            }
        }
    }

    func testArabicIsMirrored() {
        let english = makeView()
        let arabic = makeView(Self.arabic)

        XCTAssertGreaterThan(english.checkAgain.frame.midX, english.bounds.midX)
        XCTAssertLessThan(arabic.checkAgain.frame.midX, arabic.bounds.midX)
    }

    func testTheNoteComesWithoutMovingAnything() throws {
        let view = makeView()
        let note = try note(in: view)
        let places = view.subviews.map(\.frame)
        XCTAssertTrue(note.isHidden)

        view.showStillMissing()

        XCTAssertFalse(note.isHidden)
        XCTAssertEqual(view.subviews.map(\.frame), places)
    }

    // MARK: - The app

    func testTheWholeTileCarriesTheRunningApp() throws {
        let view = makeView()
        let tile = view.tile
        let name = try XCTUnwrap(tile.subviews.first)

        XCTAssertEqual(tile.pasteboardItem().string(forType: .fileURL), appURL.absoluteString)
        XCTAssertEqual(tile.accessibilityLabel(), "MISN New Design")
        XCTAssertEqual(tile.accessibilityHelp(), Self.english["instruction"])
        XCTAssertFalse(tile.mouseDownCanMoveWindow)
        let onName = view.convert(NSPoint(x: name.frame.midX, y: name.frame.midY), from: tile)
        XCTAssertTrue(tile.hitTest(onName) === tile)
    }

    // MARK: - The window

    func testStaysOverSystemSettingsAndTakesNothingFromIt() throws {
        let (_, panel) = try show()

        XCTAssertTrue(panel.styleMask.contains([.titled, .closable, .nonactivatingPanel]))
        XCTAssertEqual(panel.level, .floating)
        XCTAssertFalse(panel.hidesOnDeactivate)
        XCTAssertFalse(panel.isReleasedWhenClosed)
        XCTAssertTrue(panel.collectionBehavior.contains(
            [.canJoinAllSpaces, .fullScreenAuxiliary, .participatesInCycle]
        ))
        XCTAssertTrue(panel.isMovableByWindowBackground)
        XCTAssertEqual(panel.title, "Accessibility")
        XCTAssertEqual(panel.titleVisibility, .hidden)
    }

    func testComesOnceTheWindowOfSystemSettingsStandsStill() throws {
        let moving = NSRect(x: 100, y: 100, width: 700, height: 500)
        let settled = NSRect(x: 120, y: 100, width: 700, height: 500)
        frames = [nil, moving, settled, settled]
        let (_, panel) = try show(placeInterval: 0.02)
        XCTAssertEqual(presented, [])

        wait(0.3)

        XCTAssertEqual(presented, [panel])
        XCTAssertEqual(frames.count, 0)
    }

    func testComesWithoutAWindowOfSystemSettings() throws {
        let (_, panel) = try show(placeInterval: 0.02, placeLimit: 0.1)

        wait(0.4)

        XCTAssertEqual(presented, [panel])
    }

    // MARK: - Going away

    func testCheckAgainGoesOnlyWithThePermission() throws {
        let (controller, panel) = try show()
        let view = try view(of: panel)

        view.checkAgain.performClick(nil)
        XCTAssertNotNil(controller.panel)
        XCTAssertFalse(try note(in: view).isHidden)

        hasAccess = true
        view.checkAgain.performClick(nil)
        XCTAssertNil(controller.panel)
        XCTAssertEqual(closings, 1)
    }

    func testGoesByItselfOncePermissionIsThere() throws {
        let (controller, _) = try show(accessInterval: 0.02)
        wait(0.1)
        XCTAssertNotNil(controller.panel)

        hasAccess = true
        wait(0.1)

        XCTAssertNil(controller.panel)
        XCTAssertEqual(closings, 1)
    }

    func testReturnChecksAgainAndEscapeCloses() throws {
        let (controller, panel) = try show()
        panel.makeFirstResponder(panel.initialFirstResponder)

        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertNotNil(controller.panel)
        XCTAssertFalse(try note(in: view(of: panel)).isHidden)

        panel.sendEvent(try key("\u{1b}", code: 53, in: panel))
        XCTAssertNil(controller.panel)
        XCTAssertEqual(closings, 1)
    }

    func testTheRedButtonCloses() throws {
        let (controller, panel) = try show()

        try XCTUnwrap(panel.standardWindowButton(.closeButton)).performClick(nil)

        XCTAssertNil(controller.panel)
        XCTAssertEqual(closings, 1)
    }

    func testGoesWhenSystemSettingsQuitsAndNotWhenAnotherAppDoes() throws {
        let (controller, _) = try show()
        func quit(_ app: NSRunningApplication?) {
            notifications.post(
                name: NSWorkspace.didTerminateApplicationNotification,
                object: nil,
                userInfo: app.map { [NSWorkspace.applicationUserInfoKey: $0] }
            )
        }

        // The test host plays System Settings.
        let other = NSWorkspace.shared.runningApplications.first {
            $0.bundleIdentifier != Bundle.main.bundleIdentifier
        }
        quit(try XCTUnwrap(other))
        XCTAssertNotNil(controller.panel)

        quit(.current)
        XCTAssertNil(controller.panel)
        XCTAssertEqual(closings, 1)
    }

    func testAClosedGuideLooksForNothing() throws {
        let settings = NSRect(x: 100, y: 100, width: 700, height: 500)
        frames = Array(repeating: nil, count: 3) + [settings, settings]
        let (controller, _) = try show(accessInterval: 0.02, placeInterval: 0.02)

        controller.close()
        let looks = (checks, frames.count)
        wait(0.2)

        XCTAssertEqual(checks, looks.0)
        XCTAssertEqual(frames.count, looks.1)
        XCTAssertEqual(presented, [])
    }

    private func key(_ character: String, code: UInt16, in window: NSWindow) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: character,
            charactersIgnoringModifiers: character,
            isARepeat: false,
            keyCode: code
        ))
    }

    // MARK: - Pictures

    /// Set `MISN_WRITE_GUIDE_PICTURES=1` to look at the guide without opening it.
    func testDrawsTheGuideInBothThemes() throws {
        let shouldWrite = ProcessInfo.processInfo.environment["MISN_WRITE_GUIDE_PICTURES"] == "1"
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("misn-guide-pictures", isDirectory: true)
        if shouldWrite {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        for (language, arguments) in Self.texts {
            for scale in Self.scales {
                for theme in [NSAppearance.Name.aqua, .darkAqua] {
                    let content = makeView(arguments, scale: scale)
                    let (_, panel) = try show()
                    panel.appearance = NSAppearance(named: theme)
                    panel.setContentSize(content.frame.size)
                    panel.contentView = content
                    let palette = WindowPalette.matching(panel.effectiveAppearance)
                    for isMissing in [false, true] {
                        if isMissing { content.showStillMissing() }
                        let picture = try XCTUnwrap(content.superview).picture()
                        XCTAssertTrue(
                            picture.shows(palette.raised, at: NSPoint(x: 160, y: 8))
                        )
                        guard shouldWrite else { continue }
                        let name = [
                            "accessibility",
                            language,
                            String(Int((scale * 14).rounded())),
                            theme == .aqua ? "light" : "dark",
                            isMissing ? "missing" : "start"
                        ].joined(separator: "-")
                        try XCTUnwrap(picture.representation(using: .png, properties: [:]))
                            .write(to: folder.appendingPathComponent(name + ".png"))
                    }
                }
            }
        }
    }
}
