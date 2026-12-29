import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// The window from which the app is pulled into a list of System Settings. It
/// never comes to the screen here.
final class PermissionGuideTests: XCTestCase {
    private static let languages = ["en", "ru", "de", "fr", "ar"]
    private static let permissions: [GuidedPermission] = [.accessibility, .screenRecording]
    private static let shared: [String: [String: String]] = [
        "en": [
            "turnOn": "Turn it on. This window will close.",
            "oldEntryTitle": "Already in the list and turned on?",
            "oldEntry": """
            That's an older copy. Select it, click\u{a0}−, then drag this app in again.
            """,
            "stillMissing": "This app doesn't have access yet.",
            "checkAgain": "Check Again",
            "close": "Close"
        ],
        "ru": [
            "turnOn": "Включите его. Это окно закроется.",
            "oldEntryTitle": "Уже есть в списке и включено?",
            "oldEntry": """
            Это старая копия. Выделите её, нажмите\u{a0}− и снова перетащите это \
            приложение.
            """,
            "stillMissing": "У этого приложения пока нет доступа.",
            "checkAgain": "Проверить снова",
            "close": "Закрыть"
        ],
        "de": [
            "turnOn": "Aktiviere sie. Dieses Fenster schließt sich dann.",
            "oldEntryTitle": "Schon in der Liste und aktiviert?",
            "oldEntry": """
            Das ist eine ältere Kopie. Wähle sie aus, klicke auf\u{a0}− und ziehe diese \
            App erneut hinein.
            """,
            "stillMissing": "Diese App hat noch keinen Zugriff.",
            "checkAgain": "Erneut prüfen",
            "close": "Schließen"
        ],
        "fr": [
            "turnOn": "Activez-la. Cette fenêtre se fermera.",
            "oldEntryTitle": "Déjà dans la liste et activée\u{a0}?",
            "oldEntry": """
            C’est une copie plus ancienne. Sélectionnez-la, cliquez sur\u{a0}−, puis \
            faites de nouveau glisser cette app.
            """,
            "stillMissing": "Cette app n’a pas encore accès.",
            "checkAgain": "Vérifier à nouveau",
            "close": "Fermer"
        ],
        "ar": [
            "turnOn": "فعّله. ستُغلق هذه النافذة.",
            "oldEntryTitle": "موجود في القائمة ومفعّل بالفعل؟",
            "oldEntry": "تلك نسخة أقدم. حدّدها وانقر\u{a0}−، ثم اسحب هذا التطبيق إليها من جديد.",
            "stillMissing": "ليس لدى هذا التطبيق إذن الوصول بعد.",
            "checkAgain": "تحقق مرة أخرى",
            "close": "إغلاق"
        ]
    ]
    private static let accessibility: [String: [String: String]] = [
        "en": [
            "title": "Allow Accessibility",
            "drag": "Drag this app into the list.",
            "granted": "Accessibility is granted."
        ],
        "ru": [
            "title": "Разрешите «Универсальный доступ»",
            "drag": "Перетащите это приложение в список.",
            "granted": "Универсальный доступ разрешён."
        ],
        "de": [
            "title": "Bedienungshilfen erlauben",
            "drag": "Ziehe diese App in die Liste.",
            "granted": "Bedienungshilfen sind erlaubt."
        ],
        "fr": [
            "title": "Autoriser l’accessibilité",
            "drag": "Faites glisser cette app dans la liste.",
            "granted": "L’accessibilité est autorisée."
        ],
        "ar": [
            "title": "السماح بتسهيلات الاستخدام",
            "drag": "اسحب هذا التطبيق إلى القائمة.",
            "granted": "تم منح إذن تسهيلات الاستخدام."
        ]
    ]
    private static let screenRecording: [String: [String: String]] = [
        "en": [
            "title": "Allow Screen Recording",
            "drag": "Drag this app into the top list.",
            "reopen": """
            macOS may ask to quit and reopen the app. That's fine: your choice is kept.
            """,
            "granted": "Screen Recording is granted."
        ],
        "ru": [
            "title": "Разрешите запись экрана",
            "drag": "Перетащите это приложение в верхний список.",
            "reopen": """
            macOS может попросить завершить приложение и открыть его снова. Это \
            нормально: ваш выбор сохранится.
            """,
            "granted": "Запись экрана разрешена."
        ],
        "de": [
            "title": "Bildschirmaufnahme erlauben",
            "drag": "Ziehe diese App in die obere Liste.",
            "reopen": """
            macOS fragt vielleicht, ob die App beendet und neu geöffnet werden soll. Das \
            ist in Ordnung: Deine Auswahl bleibt erhalten.
            """,
            "granted": "Bildschirmaufnahme ist erlaubt."
        ],
        "fr": [
            "title": "Autoriser l’enregistrement de l’écran",
            "drag": "Faites glisser cette app dans la liste du haut.",
            "reopen": """
            macOS peut demander de quitter et rouvrir l’app. C’est normal\u{a0}: votre \
            choix est conservé.
            """,
            "granted": "L’enregistrement de l’écran est autorisé."
        ],
        "ar": [
            "title": "السماح بتسجيل الشاشة",
            "drag": "اسحب هذا التطبيق إلى القائمة العلوية.",
            "reopen": """
            قد يطلب macOS إنهاء التطبيق وإعادة فتحه. لا بأس: سيبقى اختيارك محفوظًا.
            """,
            "granted": "تم منح إذن تسجيل الشاشة."
        ]
    ]

    /// What Dart sends for the permission in the language.
    private static func arguments(
        _ permission: GuidedPermission,
        _ language: String = "en"
    ) -> [String: String] {
        let own = permission == .accessibility ? accessibility : screenRecording
        return (shared[language] ?? [:]).merging(own[language] ?? [:]) { _, new in new }
    }

    /// The smallest, the usual and the biggest text size of the settings.
    private static let scales: [CGFloat] = [12 / 14, 1, 20 / 14]

    /// An app outside Applications, as a build of its own is.
    private let appURL = URL(fileURLWithPath: "/Users/someone/builds/MISN New Design.app")
    private let notifications = NotificationCenter()
    private var hasAccess = false
    private var checks = 0
    /// What the next looks for the window of System Settings find, and then
    /// what all later ones find.
    private var frames: [NSRect?] = []
    private var settings: NSRect?
    private var presented: [NSPanel] = []
    private var grants = 0
    private var closings = 0
    private var controllers: [PermissionGuideController] = []

    override func setUp() {
        super.setUp()
        hasAccess = false
        checks = 0
        frames = []
        settings = nil
        presented = []
        grants = 0
        closings = 0
        controllers = []
    }

    override func tearDown() {
        controllers.forEach { $0.close() }
        super.tearDown()
    }

    private func makeView(
        _ permission: GuidedPermission = .accessibility,
        _ language: String = "en",
        scale: CGFloat = 1,
        appURL: URL? = nil
    ) -> PermissionGuideView {
        PermissionGuideView(
            text: PermissionGuideText(
                permission: permission,
                arguments: Self.arguments(permission, language)
            ),
            appURL: appURL ?? self.appURL,
            scale: scale
        )
    }

    /// A guide that has not looked for anything yet. The intervals are short,
    /// or long enough that the test does not see the timer.
    private func show(
        _ permission: GuidedPermission = .accessibility,
        accessInterval: TimeInterval = 60,
        placeInterval: TimeInterval = 60,
        placeLimit: TimeInterval = 600
    ) throws -> (PermissionGuideController, GuidePanel) {
        let controller = PermissionGuideController(
            permission: permission,
            text: PermissionGuideText(
                permission: permission,
                arguments: Self.arguments(permission)
            ),
            appURL: appURL,
            hasAccess: { [unowned self] in
                checks += 1
                return hasAccess
            },
            settingsFrame: { [unowned self] in
                frames.isEmpty ? settings : frames.removeFirst()
            },
            settingsBundleIdentifier: Bundle.main.bundleIdentifier ?? "",
            notifications: notifications,
            timing: .init(
                placeInterval: placeInterval,
                placeLimit: placeLimit,
                accessInterval: accessInterval
            ),
            present: { [unowned self] in presented.append($0) },
            onGranted: { [unowned self] in grants += 1 },
            onClose: { [unowned self] in closings += 1 }
        )
        controllers.append(controller)
        controller.show()
        return (controller, try XCTUnwrap(controller.panel))
    }

    private func view(of panel: NSPanel) throws -> PermissionGuideView {
        try XCTUnwrap(panel.contentView as? PermissionGuideView)
    }

    private func says(_ words: String?, in view: NSView) -> NSView? {
        view.subviews.first { $0.accessibilityValue() as? String == words }
    }

    /// The words that say that the permission is still missing.
    private func note(in view: NSView) throws -> NSView {
        try XCTUnwrap(says(Self.shared["en"]?["stillMissing"], in: view))
    }

    private func wait(_ time: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(time))
    }

    /// Waits for the guide to come. The run loop of a busy test host can be late
    /// with its first timer.
    private func waitUntilPresented() {
        let deadline = Date().addingTimeInterval(5)
        while presented.isEmpty, Date() < deadline {
            wait(0.05)
        }
    }

    // MARK: - Places

    func testNothingOverlapsOrLeavesTheWindowInAnyLanguageAndSize() {
        for permission in Self.permissions {
            for language in Self.languages {
                for scale in Self.scales {
                    assertNothingOverlaps(
                        makeView(permission, language, scale: scale),
                        "\(permission) \(language) \(scale)"
                    )
                }
            }
        }
    }

    private func assertNothingOverlaps(_ view: PermissionGuideView, _ name: String) {
        let places = view.subviews.map { part -> NSRect in
            guard let button = part as? PillButton else { return part.frame }
            return button.convert(button.pill, to: view)
        }
        XCTAssertEqual(view.frame.width, 320)
        for (index, place) in places.enumerated() {
            XCTAssertTrue(view.bounds.contains(place), name)
            for other in places[(index + 1)...] {
                XCTAssertFalse(place.intersects(other), name)
            }
        }
    }

    func testArabicIsMirrored() {
        let english = makeView()
        let arabic = makeView(.accessibility, "ar")

        XCTAssertGreaterThan(english.checkAgain.frame.midX, english.bounds.midX)
        XCTAssertLessThan(arabic.checkAgain.frame.midX, arabic.bounds.midX)
        XCTAssertGreaterThan(arabic.closeButton.frame.midX, arabic.checkAgain.frame.midX)
        XCTAssertEqual(english.tile.gripSide, .right)
        XCTAssertEqual(arabic.tile.gripSide, .left)
    }

    func testCheckAgainStandsAboveCloseOnlyWhereOneRowIsTooNarrow() {
        let oneRow = makeView()
        XCTAssertEqual(oneRow.checkAgain.frame.minY, oneRow.closeButton.frame.minY)
        XCTAssertLessThan(oneRow.closeButton.frame.maxX, oneRow.checkAgain.frame.midX)

        let stacked = makeView(.accessibility, "ru", scale: 20 / 14)
        XCTAssertLessThan(stacked.checkAgain.frame.midY, stacked.closeButton.frame.minY)
    }

    func testOnlyScreenRecordingSpeaksOfReopeningTheApp() {
        let reopen = Self.screenRecording["en"]?["reopen"]

        XCTAssertNotNil(says(reopen, in: makeView(.screenRecording)))
        XCTAssertNil(says(reopen, in: makeView(.accessibility)))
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
        XCTAssertEqual(tile.accessibilityHelp(), Self.accessibility["en"]?["drag"])
        XCTAssertFalse(tile.mouseDownCanMoveWindow)
        let onName = view.convert(NSPoint(x: name.frame.midX, y: name.frame.midY), from: tile)
        XCTAssertTrue(tile.hitTest(onName) === tile)
    }

    func testTheTileFadesWhileTheAppIsOnItsWay() {
        let tile = makeView().tile
        let session = NSDraggingSession()

        tile.draggingSession(session, willBeginAt: .zero)
        XCTAssertEqual(tile.alphaValue, 0.4, accuracy: 0.001)

        tile.draggingSession(session, endedAt: .zero, operation: [])
        XCTAssertEqual(tile.alphaValue, 1)
    }

    func testTheDotsTakeTheSideThatTheArrowLeaves() {
        let tile = makeView().tile
        XCTAssertNil(tile.arrow)

        tile.arrow = .left
        XCTAssertEqual(tile.gripSide, .right)

        tile.arrow = .right
        XCTAssertEqual(tile.gripSide, .left)
    }

    func testTheArrowPointsToSystemSettingsAndFollowsIt() throws {
        let farLeft = NSRect(x: -20_000, y: 100, width: 700, height: 500)
        let farRight = NSRect(x: 20_000, y: 100, width: 700, height: 500)
        for permission in Self.permissions {
            settings = farLeft
            let (_, panel) = try show(permission, accessInterval: 0.02, placeInterval: 0.02)
            let tile = try view(of: panel).tile
            wait(0.2)
            XCTAssertEqual(tile.arrow, .left)

            settings = farRight
            wait(0.1)
            XCTAssertEqual(tile.arrow, .right)

            settings = nil
            wait(0.1)
            XCTAssertNil(tile.arrow)
        }
    }

    // MARK: - The window

    func testStaysOverSystemSettingsAndTakesNothingFromIt() throws {
        for permission in Self.permissions {
            let (_, panel) = try show(permission)

            XCTAssertTrue(panel.styleMask.contains([.titled, .closable, .nonactivatingPanel]))
            XCTAssertEqual(panel.level, .floating)
            XCTAssertFalse(panel.hidesOnDeactivate)
            XCTAssertFalse(panel.isReleasedWhenClosed)
            XCTAssertTrue(panel.collectionBehavior.contains(
                [.canJoinAllSpaces, .fullScreenAuxiliary, .participatesInCycle]
            ))
            XCTAssertTrue(panel.isMovableByWindowBackground)
            XCTAssertEqual(panel.title, Self.arguments(permission)["title"])
            XCTAssertEqual(panel.titleVisibility, .hidden)
            XCTAssertEqual(panel.standardWindowButton(.miniaturizeButton)?.isHidden, true)
            XCTAssertEqual(panel.standardWindowButton(.zoomButton)?.isHidden, true)
        }
    }

    func testComesOnceTheWindowOfSystemSettingsStandsStill() throws {
        let moving = NSRect(x: 100, y: 100, width: 700, height: 500)
        let still = NSRect(x: 120, y: 100, width: 700, height: 500)
        frames = [nil, moving, still, still]
        let (_, panel) = try show(placeInterval: 0.02)
        XCTAssertEqual(presented, [])

        waitUntilPresented()

        XCTAssertEqual(presented, [panel])
        XCTAssertEqual(frames.count, 0)
    }

    func testComesWithoutAWindowOfSystemSettings() throws {
        let (_, panel) = try show(placeInterval: 0.02, placeLimit: 0.1)

        waitUntilPresented()

        XCTAssertEqual(presented, [panel])
    }

    // MARK: - Going away

    func testCheckAgainGoesOnlyWithThePermission() throws {
        let (controller, panel) = try show(.screenRecording)
        let view = try view(of: panel)

        view.checkAgain.performClick(nil)
        XCTAssertNotNil(controller.panel)
        XCTAssertFalse(try note(in: view).isHidden)

        hasAccess = true
        view.checkAgain.performClick(nil)
        XCTAssertNil(controller.panel)
        XCTAssertEqual(grants, 1)
        XCTAssertEqual(closings, 1)
    }

    func testGoesByItselfOncePermissionIsThere() throws {
        for permission in Self.permissions {
            hasAccess = false
            let (controller, _) = try show(permission, accessInterval: 0.02)
            wait(0.1)
            XCTAssertNotNil(controller.panel)

            hasAccess = true
            wait(0.1)

            XCTAssertNil(controller.panel)
        }
        XCTAssertEqual(grants, 2)
        XCTAssertEqual(closings, 2)
    }

    func testReturnChecksAgainAndEscapeCloses() throws {
        let (controller, panel) = try show()
        panel.makeFirstResponder(panel.initialFirstResponder)

        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertNotNil(controller.panel)
        XCTAssertFalse(try note(in: view(of: panel)).isHidden)

        _ = panel.performKeyEquivalent(with: try key("\u{1b}", code: 53, in: panel))
        XCTAssertNil(controller.panel)
        XCTAssertEqual(grants, 0)
        XCTAssertEqual(closings, 1)
    }

    func testCloseAndTheRedButtonCloseWithoutAGrant() throws {
        let (first, firstPanel) = try show()
        try view(of: firstPanel).closeButton.performClick(nil)
        XCTAssertNil(first.panel)

        let (second, secondPanel) = try show(.screenRecording)
        try XCTUnwrap(secondPanel.standardWindowButton(.closeButton)).performClick(nil)
        XCTAssertNil(second.panel)

        XCTAssertEqual(grants, 0)
        XCTAssertEqual(closings, 2)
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
        let window = NSRect(x: 100, y: 100, width: 700, height: 500)
        frames = Array(repeating: nil, count: 3) + [window, window]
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
            print("Guide pictures: \(folder.path)")
        }
        for permission in Self.permissions {
            for language in Self.languages {
                for scale in Self.scales {
                    for theme in [NSAppearance.Name.aqua, .darkAqua] {
                        // The test host is the app, with its icon and name.
                        let content = makeView(
                            permission,
                            language,
                            scale: scale,
                            appURL: Bundle.main.bundleURL
                        )
                        // System Settings is usually left of the guide.
                        content.tile.arrow = .left
                        let name = [
                            "\(permission)",
                            language,
                            String(Int((scale * 14).rounded())),
                            theme == .aqua ? "light" : "dark"
                        ].joined(separator: "-")
                        try draw(content, theme: theme, into: shouldWrite ? folder : nil, as: name)
                    }
                }
            }
        }
    }

    /// Draws the window before and after Check Again has found nothing.
    private func draw(
        _ content: PermissionGuideView,
        theme: NSAppearance.Name,
        into folder: URL?,
        as name: String
    ) throws {
        let (controller, panel) = try show()
        panel.appearance = NSAppearance(named: theme)
        panel.setContentSize(content.frame.size)
        panel.contentView = content
        let palette = WindowPalette.matching(panel.effectiveAppearance)
        for isMissing in [false, true] {
            if isMissing { content.showStillMissing() }
            let picture = try XCTUnwrap(content.superview).picture()
            XCTAssertTrue(picture.shows(palette.raised, at: NSPoint(x: 160, y: 8)), name)
            guard let folder else { continue }
            let file = name + (isMissing ? "-missing" : "-start") + ".png"
            try XCTUnwrap(picture.representation(using: .png, properties: [:]))
                .write(to: folder.appendingPathComponent(file))
        }
        controller.close()
    }
}
