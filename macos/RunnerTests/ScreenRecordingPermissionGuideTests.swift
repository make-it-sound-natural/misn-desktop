import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// The window that helps with the permission for screen recording. It never
/// comes to the screen here.
final class ScreenRecordingPermissionGuideTests: XCTestCase {
    /// `runModal` waits for the user. The main queue has to go on meanwhile, or
    /// System Settings would not open beside the guide.
    func testTheMainQueueGoesOnWhileTheGuideIsOpen() {
        let hasEnded = expectation(description: "the guide has closed")
        var wentOn = false

        ScreenRecordingPermissionGuideController.afterThisEvent {
            DispatchQueue.main.async { wentOn = true }
            // Waits like a modal window.
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            XCTAssertTrue(wentOn)
            hasEnded.fulfill()
        }

        wait(for: [hasEnded], timeout: 2)
    }

    private static let russian: [String: Any] = [
        "title": "Требуется разрешение на запись экрана",
        "message": """
        Включите Make It Sound Natural в настройках записи экрана, \
        затем проверьте снова.
        """,
        "dragInstruction": """
        Перетащите это приложение в список «Запись экрана», затем включите его.
        """,
        "openSettings": "Открыть Системные настройки",
        "revealInFinder": "Показать в Finder",
        "checkAgain": "Проверить снова",
        "cancel": "Отмена",
        "stillMissing": "Разрешение на запись экрана всё ещё не выдано.",
        "manualAddRequired": false
    ]
    private static let english: [String: Any] = [
        "message": "Enable Make It Sound Natural in Screen Recording, then check again.",
        "manualAddRequired": false
    ]
    private static let german: [String: Any] = [
        "title": "Berechtigung für Bildschirmaufnahme erforderlich",
        "message": """
        Aktivieren Sie Make It Sound Natural in der Bildschirmaufnahme \
        und prüfen Sie dann erneut.
        """,
        "openSettings": "Systemeinstellungen öffnen",
        "revealInFinder": "Im Finder anzeigen",
        "checkAgain": "Erneut prüfen",
        "cancel": "Abbrechen",
        "manualAddRequired": true
    ]
    private static let arabic: [String: Any] = [
        "title": "مطلوب إذن تسجيل الشاشة",
        "message": "فعّل Make It Sound Natural في تسجيل الشاشة، ثم تحقق مرة أخرى.",
        "openSettings": "فتح إعدادات النظام",
        "checkAgain": "التحقق مرة أخرى",
        "cancel": "إلغاء",
        "stillMissing": "لم يتم منح إذن تسجيل الشاشة بعد.",
        "manualAddRequired": false
    ]
    private static let texts = [
        "ru": russian, "en": english, "de": german, "ar": arabic
    ]
    /// The biggest text size that the settings offer.
    private static let big: CGFloat = 20 / 14

    private let appURL = Bundle.main.bundleURL
    private var answers: [NSApplication.ModalResponse] = []
    private var hasAccess = false

    override func setUp() {
        super.setUp()
        answers = []
        hasAccess = false
    }

    private func makeView(
        _ arguments: [String: Any],
        scale: CGFloat = 1
    ) -> ScreenRecordingPermissionGuideView {
        ScreenRecordingPermissionGuideView(
            text: ScreenRecordingPermissionGuideText(arguments: arguments),
            appURL: appURL,
            scale: scale
        )
    }

    private func makeController(
        _ arguments: [String: Any] = english
    ) -> ScreenRecordingPermissionGuideController {
        ScreenRecordingPermissionGuideController(
            text: ScreenRecordingPermissionGuideText(arguments: arguments),
            hasAccess: { [unowned self] in hasAccess },
            finish: { [unowned self] in answers.append($0) }
        )
    }

    /// The words that say that the permission is still missing.
    private func note(in view: NSView, _ arguments: [String: Any] = english) throws -> NSView {
        let words = ScreenRecordingPermissionGuideText(arguments: arguments).stillMissing
        return try XCTUnwrap(
            view.subviews.first { $0.accessibilityValue() as? String == words }
        )
    }

    // MARK: - Places

    func testIsAsHighAsItsTextsNeed() {
        XCTAssertEqual(makeView(Self.russian).frame.size, NSSize(width: 560, height: 245))
        XCTAssertEqual(
            makeView(Self.russian, scale: Self.big).frame.size,
            NSSize(width: 560, height: 387)
        )
    }

    func testNothingOverlapsInAnyLanguageAndSize() {
        for (language, arguments) in Self.texts {
            for scale: CGFloat in [12 / 14, 1, Self.big] {
                let view = makeView(arguments, scale: scale)
                let places = view.subviews.map { part -> NSRect in
                    guard let button = part as? PillButton else { return part.frame }
                    return button.convert(button.pill, to: view)
                }
                for (index, place) in places.enumerated() {
                    XCTAssertTrue(view.bounds.contains(place), "\(language) \(scale)")
                    for other in places[(index + 1)...] {
                        XCTAssertFalse(place.intersects(other), "\(language) \(scale)")
                    }
                }
            }
        }
    }

    func testTheButtonsGoOnInASecondRowWhenTheyAreTooWide() {
        let usual = makeView(Self.russian)
        XCTAssertEqual(usual.cancel.frame.minY, usual.openSettings.frame.minY)

        let big = makeView(Self.russian, scale: Self.big)
        XCTAssertEqual(big.cancel.frame.minY, big.openSettings.frame.minY + 42 + 8)
        XCTAssertEqual(big.checkAgain.frame.minY, big.cancel.frame.minY)
        XCTAssertEqual(big.checkAgain.frame.maxX, usual.checkAgain.frame.maxX)
    }

    func testArabicIsMirrored() throws {
        let view = makeView(Self.arabic)
        let icon = try XCTUnwrap(view.subviews.first { $0 is DraggableAppIcon })

        XCTAssertGreaterThan(icon.frame.minX, view.bounds.midX)
        XCTAssertLessThan(view.checkAgain.frame.minX, view.cancel.frame.minX)
        XCTAssertLessThan(view.cancel.frame.minX, view.openSettings.frame.minX)
    }

    // MARK: - The note

    func testTheNoteComesWithoutMovingAnything() throws {
        let view = makeView(Self.russian)
        let note = try note(in: view, Self.russian)
        let places = view.subviews.map(\.frame)
        XCTAssertTrue(note.isHidden)

        view.showStillMissing()

        XCTAssertFalse(note.isHidden)
        XCTAssertEqual(view.subviews.map(\.frame), places)
    }

    func testEveryFailedCheckShakesTheNoteUnlessMacOSAsksForLessMotion() throws {
        let view = makeView(Self.english)
        let layer = try XCTUnwrap(note(in: view).layer)
        let isCalm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        for _ in 1...2 {
            layer.removeAllAnimations()
            view.showStillMissing()
            XCTAssertEqual(layer.animation(forKey: "shake") == nil, isCalm)
        }
    }

    // MARK: - Answers

    func testCheckAgainGoesOnOnlyWithThePermission() throws {
        let controller = makeController()
        let view = try XCTUnwrap(
            controller.makePanel().contentView as? ScreenRecordingPermissionGuideView
        )

        view.checkAgain.performClick(nil)
        XCTAssertEqual(answers, [])
        XCTAssertFalse(try note(in: view).isHidden)

        hasAccess = true
        view.checkAgain.performClick(nil)
        XCTAssertEqual(answers, [.OK])
    }

    func testEscapeCancelsAndReturnChecksAgain() throws {
        let controller = makeController()
        let panel = controller.makePanel()
        panel.makeFirstResponder(panel.initialFirstResponder)
        hasAccess = true

        panel.sendEvent(try key("\u{1b}", code: 53, in: panel))
        XCTAssertEqual(answers, [.cancel])

        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertEqual(answers, [.cancel, .OK])
    }

    func testTheRedButtonCancelsAndLeavesTheClosingToTheGuide() {
        let controller = makeController()

        XCTAssertFalse(controller.windowShouldClose(controller.makePanel()))
        XCTAssertEqual(answers, [.cancel])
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

    // MARK: - The window

    func testTabGoesThroughTheButtonsAsTheyAreRead() throws {
        for (arguments, isListed) in [(Self.english, true), (Self.german, false)] {
            let controller = makeController(arguments)
            let panel = controller.makePanel()
            let view = try XCTUnwrap(panel.contentView as? ScreenRecordingPermissionGuideView)
            XCTAssertTrue(panel.initialFirstResponder === view.checkAgain)
            panel.makeFirstResponder(view.checkAgain)

            let order = isListed
                ? [view.openSettings, view.cancel, view.checkAgain]
                : [view.openSettings, view.revealInFinder, view.cancel, view.checkAgain]
            for button in order {
                panel.selectNextKeyView(nil)
                XCTAssertTrue(panel.firstResponder === button, button.title)
            }
        }
    }

    func testStaysBesideSystemSettings() {
        XCTAssertFalse(makeController().makePanel().hidesOnDeactivate)
    }

    func testVoiceOverSaysTheTitleThatNobodySees() {
        let panel = makeController(Self.russian).makePanel()

        XCTAssertEqual(panel.title, "Требуется разрешение на запись экрана")
        XCTAssertEqual(panel.titleVisibility, .hidden)
    }

    func testTheEmptyPartMovesTheWindowAndTheIconDoesNot() throws {
        let panel = makeController().makePanel()
        let view = try XCTUnwrap(panel.contentView)
        let icon = try XCTUnwrap(view.subviews.first { $0 is DraggableAppIcon })

        XCTAssertTrue(panel.isMovableByWindowBackground)
        XCTAssertTrue(view.mouseDownCanMoveWindow)
        XCTAssertFalse(icon.mouseDownCanMoveWindow)
    }

    // MARK: - The icon

    func testTheIconStandsForTheAppWhateverTheListKnows() throws {
        for arguments in [Self.english, Self.german] {
            let view = makeView(arguments)
            let icon = try XCTUnwrap(
                view.subviews.compactMap { $0 as? DraggableAppIcon }.first
            )

            XCTAssertEqual(icon.frame, NSRect(x: 27, y: 53, width: 58, height: 58))
            XCTAssertEqual(
                icon.pasteboardItem().string(forType: .fileURL),
                appURL.absoluteString
            )
            XCTAssertEqual(icon.accessibilityLabel(), "Make It Sound Natural")
            XCTAssertEqual(
                icon.toolTip,
                "Drag this app into the Screen Recording list, then enable it."
            )
        }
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
            for scale in [1, Self.big] {
                for theme in [NSAppearance.Name.aqua, .darkAqua] {
                    let content = makeView(arguments, scale: scale)
                    let panel = makeController().makePanel()
                    panel.appearance = NSAppearance(named: theme)
                    panel.setContentSize(content.frame.size)
                    panel.contentView = content
                    let palette = WindowPalette.matching(panel.effectiveAppearance)
                    for isMissing in [false, true] {
                        if isMissing { content.showStillMissing() }
                        let picture = try XCTUnwrap(content.superview).picture()
                        let button = content.checkAgain.frame
                        XCTAssertTrue(
                            picture.shows(palette.raised, at: NSPoint(x: 300, y: 8))
                        )
                        XCTAssertTrue(picture.shows(
                            palette.solid.ground,
                            at: NSPoint(x: button.minX + 15, y: button.midY)
                        ))
                        guard shouldWrite else { continue }
                        let name = [
                            language,
                            scale == 1 ? "14" : "20",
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
