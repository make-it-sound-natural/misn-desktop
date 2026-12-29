import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// Unscheduled timers for one guide. The two repeating timers have
/// distinct intervals, and only the delayed close fires just once.
final class GuideTimers {
    private(set) var access: Timer?
    private(set) var placement: Timer?
    private(set) var close: Timer?

    func register(_ timer: Timer) {
        let timing = PermissionGuideController.Timing()
        switch timer.timeInterval {
        case timing.accessInterval: access = timer
        case timing.placeInterval: placement = timer
        case 0: close = timer
        default: XCTFail("Unexpected guide timer")
        }
    }

    func place(after looks: Int = 2) throws {
        let timer = try XCTUnwrap(placement)
        for _ in 0..<looks {
            XCTAssertTrue(timer.isValid)
            timer.fire()
        }
        XCTAssertFalse(timer.isValid)
    }

    func checkAccess() throws {
        let timer = try XCTUnwrap(access)
        XCTAssertTrue(timer.isValid)
        timer.fire()
    }
}

/// The window from which the app is pulled into a list of System Settings. It
/// never comes to the screen here.
final class PermissionGuideTests: XCTestCase {
    private static let languages = ["en", "ru", "de", "es", "fr", "pt", "ja", "zh", "ar"]
    private static let permissions: [GuidedPermission] = [.accessibility, .screenRecording]
    private static let steps: [PermissionGuideView.Step] = [.start, .turnOn, .oldEntry, .granted]

    /// What Dart sends for the permission in the language, from the files that
    /// its words come from.
    private static func arguments(
        _ permission: GuidedPermission,
        _ language: String = "en"
    ) -> [String: String] {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("../../lib/l10n/app_\(language).arb")
        guard
            let data = try? Data(contentsOf: file),
            let messages = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            XCTFail("No words for \(language)")
            return [:]
        }
        let isRecording = permission == .screenRecording
        let keys = [
            "title": isRecording
                ? "permissionGuideScreenRecordingTitle" : "permissionGuideAccessibilityTitle",
            "drag": isRecording ? "permissionGuideDragTop" : "permissionGuideDrag",
            "turnOn": "permissionGuideTurnOn",
            "link": "permissionGuideAlreadyOn",
            "oldEntryTitle": "permissionGuideOldEntryTitle",
            "oldEntry": "permissionGuideOldEntry",
            "granted": isRecording ? "screenRecordingGranted" : "onboardingAccessibilityGranted"
        ]
        return keys.compactMapValues { messages[$0] as? String }
    }

    /// The smallest, the usual and the biggest text size of the settings.
    private static let scales: [CGFloat] = [12 / 14, 1, 20 / 14]

    /// The window of System Settings left and right of where the guide can be.
    private static let farLeft = NSRect(x: -20_000, y: 100, width: 700, height: 500)
    private static let farRight = NSRect(x: 20_000, y: 100, width: 700, height: 500)

    /// An app outside Applications, as a build of its own is.
    private let appURL = URL(fileURLWithPath: "/Users/someone/builds/MISN New Design.app")
    private let notifications = NotificationCenter()
    private var hasAccess = false
    private var checks = 0
    /// What the next looks for the window of System Settings find, and then
    /// what all later ones find.
    private var frames: [NSRect?] = []
    private var settings: NSRect?
    private var looks = 0
    private var screen = NSRect(x: 0, y: 0, width: 1440, height: 875)
    private var presented: [NSPanel] = []
    private var grants = 0
    private var closings = 0
    private var dismissals = 0
    private var controllers: [PermissionGuideController] = []
    private var textScale: CGFloat = 1

    private var timers = GuideTimers()
    private var hasKeyboard = false

    override func setUp() {
        super.setUp()
        hasAccess = false
        checks = 0
        frames = []
        settings = nil
        looks = 0
        screen = NSRect(x: 0, y: 0, width: 1440, height: 875)
        presented = []
        grants = 0
        closings = 0
        dismissals = 0
        controllers = []
        textScale = StatusBubble.shared.textScale
        StatusBubble.shared.textScale = 1
    }

    override func tearDown() {
        controllers.forEach { $0.close() }
        StatusBubble.shared.textScale = textScale
        super.tearDown()
    }

    private func makeView(
        _ permission: GuidedPermission = .accessibility,
        _ language: String = "en",
        scale: CGFloat = 1,
        appURL: URL? = nil,
        isCalm: Bool = false
    ) -> PermissionGuideView {
        PermissionGuideView(
            text: PermissionGuideText(arguments: Self.arguments(permission, language)),
            appURL: appURL ?? self.appURL,
            scale: scale,
            isCalm: { isCalm }
        )
    }

    private func show(
        _ permission: GuidedPermission = .accessibility,
        _ language: String = "en",
        placeLimit: TimeInterval = PermissionGuideController.Timing().placeLimit
    ) throws -> (PermissionGuideController, GuidePanel) {
        timers = GuideTimers()
        let controller = PermissionGuideController(
            permission: permission,
            text: PermissionGuideText(arguments: Self.arguments(permission, language)),
            appURL: appURL,
            hasAccess: { [unowned self] in
                checks += 1
                return hasAccess
            },
            settingsFrame: { [unowned self] in
                looks += 1
                return frames.isEmpty ? settings : frames.removeFirst()
            },
            visibleFrame: { [unowned self] _ in screen },
            settingsBundleIdentifier: Bundle.main.bundleIdentifier ?? "",
            notifications: notifications,
            timing: .init(placeLimit: placeLimit),
            scheduleTimer: timers.register,
            isKey: { [unowned self] _ in hasKeyboard },
            present: { [unowned self] in presented.append($0) },
            onGranted: { [unowned self] in grants += 1 },
            onClose: { [unowned self] in closings += 1 },
            onDismiss: { [unowned self] in dismissals += 1 }
        )
        controllers.append(controller)
        controller.show()
        return (controller, try XCTUnwrap(controller.panel))
    }

    /// A guide that has come beside a window of System Settings on the left.
    private func showBesideSettings(
        _ permission: GuidedPermission = .accessibility,
        _ language: String = "en"
    ) throws -> (PermissionGuideController, GuidePanel, PermissionGuideView) {
        settings = NSRect(x: 100, y: 200, width: 700, height: 500)
        presented = []
        let (controller, panel) = try show(permission, language)
        try timers.place()
        XCTAssertEqual(presented, [panel])
        XCTAssertFalse(panel.isVisible)
        return (controller, panel, try view(of: panel))
    }

    /// Where the mouse can be pressed. The place of the link is bare window
    /// once it has nothing to say.
    private enum Spot: CaseIterable {
        case window, titleBar, icon, link
    }

    private func point(
        of spot: Spot,
        in panel: GuidePanel,
        _ view: PermissionGuideView
    ) -> NSPoint {
        func middle(_ part: NSView) -> NSPoint {
            view.convert(NSPoint(x: part.frame.midX, y: part.frame.midY), to: nil)
        }
        switch spot {
        case .window: return NSPoint(x: 10, y: 10)
        case .titleBar: return NSPoint(x: panel.frame.width / 2, y: panel.frame.height - 10)
        case .icon: return middle(view.icon)
        case .link: return middle(view.link)
        }
    }

    private func mouseEvent(
        _ type: NSEvent.EventType,
        at point: NSPoint,
        in panel: NSPanel
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.mouseEvent(
            with: type,
            location: point,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: panel.windowNumber,
            context: nil,
            eventNumber: 0,
            clickCount: 1,
            pressure: 1
        ))
    }

    private func showHiddenGuide(
        _ permission: GuidedPermission,
        step: PermissionGuideView.Step
    ) throws -> (PermissionGuideController, GuidePanel, PermissionGuideView) {
        hasAccess = false
        let (controller, panel, view) = try showBesideSettings(permission)
        switch step {
        case .start: break
        case .turnOn: drag(view, to: onSettings)
        case .oldEntry: view.link.performClick(nil)
        case .granted:
            hasAccess = true
            try timers.checkAccess()
        }
        XCTAssertEqual(view.step, step)
        XCTAssertFalse(panel.isKeyWindow)
        return (controller, panel, view)
    }

    private func view(of panel: NSPanel) throws -> PermissionGuideView {
        try XCTUnwrap(panel.contentView as? PermissionGuideView)
    }

    /// Pulls the app to a place on the screen, where something does
    /// `operation` with it.
    private func drag(
        _ view: PermissionGuideView,
        to point: NSPoint,
        _ operation: NSDragOperation = .copy
    ) {
        let session = NSDraggingSession()
        view.icon.draggingSession(session, willBeginAt: .zero)
        view.icon.draggingSession(session, endedAt: point, operation: operation)
    }

    /// How far the tile is out of its place: to the left is negative.
    private func offset(of view: PermissionGuideView) -> CGFloat {
        view.icon.convert(view.icon.tile, to: view).midX - view.bounds.midX
    }

    private var onSettings: NSPoint { NSPoint(x: 400, y: 400) }
    private var elsewhere: NSPoint { NSPoint(x: 1300, y: 50) }

    // MARK: - Words

    func testIsSmallWithTheSentenceAndTheLink() {
        for permission in Self.permissions {
            let view = makeView(permission)

            XCTAssertEqual(view.frame.size, NSSize(width: 240, height: 216))
            XCTAssertEqual(view.words, Self.arguments(permission)["drag"])
            XCTAssertFalse(view.link.isHidden)
            XCTAssertEqual(view.link.title, "Already turned on?")
        }
    }

    func testEveryStepHasItsWords() {
        for permission in Self.permissions {
            let words = Self.arguments(permission)
            let view = makeView(permission)

            view.step = .turnOn
            XCTAssertEqual(view.words, "Make sure it's turned on")
            XCTAssertFalse(view.link.isHidden)

            view.step = .oldEntry
            XCTAssertEqual(
                view.words,
                "Remove the old copy first Select it, click\u{a0}− below the list, "
                    + "then drag this in again."
            )
            XCTAssertTrue(view.link.isHidden)
            XCTAssertGreaterThan(view.frame.height, 216)

            view.step = .granted
            XCTAssertEqual(view.words, words["granted"])
            XCTAssertTrue(view.link.isHidden)
            // The room of the link stays below one or two lines.
            XCTAssertTrue([216, 237].contains(view.frame.height), "\(view.frame.height)")
        }
    }

    func testADropOnSystemSettingsAsksToCheckThatTheAppIsOn() throws {
        for permission in Self.permissions {
            let (_, _, view) = try showBesideSettings(permission)
            let words = view.words
            let session = NSDraggingSession()

            view.icon.draggingSession(session, willBeginAt: .zero)
            // Only the dashed place stays, and the words.
            XCTAssertEqual(view.icon.alphaValue, 0)
            XCTAssertEqual(view.words, words)
            XCTAssertFalse(view.link.isHidden)

            view.icon.draggingSession(session, endedAt: onSettings, operation: .copy)
            XCTAssertEqual(view.icon.alphaValue, 1)
            XCTAssertEqual(view.step, .turnOn)
        }
    }

    func testAfterAnyOtherDragTheWindowSaysWhatItSaid() throws {
        for permission in Self.permissions {
            let (_, _, view) = try showBesideSettings(permission)
            for step in [PermissionGuideView.Step.start, .turnOn, .oldEntry] {
                view.step = step

                drag(view, to: onSettings, [])
                XCTAssertEqual(view.step, step, "cancelled")
                XCTAssertEqual(view.icon.alphaValue, 1)

                drag(view, to: elsewhere)
                XCTAssertEqual(view.step, step, "elsewhere")

                settings = nil
                drag(view, to: onSettings)
                XCTAssertEqual(view.step, step, "without System Settings")
                settings = NSRect(x: 100, y: 200, width: 700, height: 500)
            }
        }
    }

    func testTheLinkShowsWhatToDoAboutAnOldCopyAndADropGoesOn() throws {
        for permission in Self.permissions {
            let (_, panel, view) = try showBesideSettings(permission)
            for before in [PermissionGuideView.Step.start, .turnOn] {
                view.step = before

                view.link.performClick(nil)
                XCTAssertEqual(view.step, .oldEntry)
                XCTAssertEqual(panel.frame.height, view.frame.height)

                drag(view, to: onSettings)
                XCTAssertEqual(view.step, .turnOn)
                XCTAssertEqual(panel.frame.height, 216)
            }
        }
    }

    // MARK: - Places

    func testTheWindowGrowsDownwardAndStaysOnTheScreen() throws {
        let (_, panel, view) = try showBesideSettings()
        let top = panel.frame.maxY

        view.link.performClick(nil)
        XCTAssertEqual(panel.frame.maxY, top)
        XCTAssertGreaterThan(panel.frame.height, 216)

        drag(view, to: onSettings)
        panel.setFrameOrigin(NSPoint(x: 900, y: 8))
        view.link.performClick(nil)
        XCTAssertEqual(panel.frame.minY, 8)
        XCTAssertEqual(panel.frame.height, view.frame.height)
    }

    func testTheHelpInRussianAtTheLargestSizeFitsASmallScreen() throws {
        StatusBubble.shared.textScale = 20 / 14
        screen = NSRect(x: 0, y: 0, width: 1280, height: 720)
        for permission in Self.permissions {
            let (_, panel, view) = try showBesideSettings(permission, "ru")

            view.link.performClick(nil)

            XCTAssertTrue(screen.contains(panel.frame), "\(panel.frame)")
            XCTAssertEqual(panel.frame.height, view.frame.height)
        }
    }

    func testNothingOverlapsOrLeavesTheWindowInAnyLanguageAndSize() {
        for permission in Self.permissions {
            for language in Self.languages {
                for scale in Self.scales {
                    let view = makeView(permission, language, scale: scale)
                    for step in Self.steps {
                        view.step = step
                        for side in [GuideArrow.left, .right] {
                            view.arrow = side
                            assertNothingOverlaps(view, "\(permission) \(language) \(scale) \(step)")
                        }
                    }
                }
            }
        }
    }

    private func assertNothingOverlaps(_ view: PermissionGuideView, _ name: String) {
        // The close button, the sign beside the icon, and the way of the icon.
        let close = NSRect(x: 12, y: 13, width: 14, height: 14)
        let sign = NSRect(x: view.arrow == .left ? 18 : 194, y: 76, width: 28, height: 20)
        let out = view.arrow == .left ? -PermissionGuideView.lean : PermissionGuideView.lean
        let icon = NSRect(x: 74, y: 40, width: 92, height: 92).offsetBy(dx: out, dy: 0)
        let way = view.step == .start ? icon.union(icon.offsetBy(dx: out, dy: 0)) : icon
        var places = [close, sign, way]
        places += view.subviews.compactMap { part -> NSRect? in
            if part is TextBlock { return part.frame }
            guard part === view.link, !part.isHidden else { return nil }
            return part.frame.insetBy(dx: GuideLink.ringRoom.width, dy: GuideLink.ringRoom.height)
        }
        XCTAssertEqual(view.frame.width, 240)
        for (index, place) in places.enumerated() {
            XCTAssertTrue(view.bounds.contains(place), name)
            for other in places[(index + 1)...] {
                XCTAssertFalse(place.intersects(other), "\(name) \(place) \(other)")
            }
        }
    }

    func testNoWordIsWiderThanALineInAnyLanguageAndSize() {
        for permission in Self.permissions {
            for language in Self.languages {
                let words = Self.arguments(permission, language)
                for scale in Self.scales {
                    for (key, value) in words where key != "title" {
                        let isSentence = ["drag", "turnOn", "oldEntryTitle", "granted"].contains(key)
                        let style: TextBlock.Style = isSentence ? .sentence(scale) : .help(scale)
                        let font = style.fitting(value, into: 200).font
                        // Japanese and Chinese have no spaces and break anywhere.
                        guard !["ja", "zh"].contains(language) else { continue }
                        for word in value.split(separator: " ") {
                            XCTAssertLessThanOrEqual(
                                CTLine.of(String(word), font: font).width,
                                200,
                                "\(language) \(scale) \(word)"
                            )
                        }
                        // Smaller only as far as the word asks.
                        XCTAssertGreaterThan(font.pointSize, 0.8 * style.font.pointSize)
                    }
                }
            }
        }
    }

    func testTheWordsOfArabicStandTheSameButTheStageDoesNotTurn() {
        let view = makeView(.accessibility, "ar")
        func places() -> [NSRect] {
            view.subviews.filter { $0 is TextBlock || $0 === view.link }.map(\.frame)
        }

        view.arrow = .left
        XCTAssertEqual(offset(of: view), -12)
        let words = places()

        view.arrow = .right
        XCTAssertEqual(offset(of: view), 12)
        XCTAssertEqual(places(), words)
    }

    func testTheIconLeansToSystemSettingsAndFollowsIt() throws {
        for permission in Self.permissions {
            settings = Self.farLeft
            let (_, panel) = try show(permission)
            let view = try view(of: panel)
            try timers.place()
            XCTAssertEqual(view.arrow, .left)
            XCTAssertEqual(offset(of: view), -12)

            settings = Self.farRight
            try timers.checkAccess()
            XCTAssertEqual(view.arrow, .right)
            XCTAssertEqual(offset(of: view), 12)

            settings = nil
            try timers.checkAccess()
            XCTAssertNil(view.arrow)
            XCTAssertEqual(offset(of: view), 0)
        }
    }

    // MARK: - Motion

    func testTheIconPullsThreeTimesAndThenRests() {
        let view = makeView()
        view.arrow = .left
        view.startPulling()

        XCTAssertTrue(view.advance(1))
        XCTAssertEqual(offset(of: view), -12, accuracy: 0.1)
        for _ in 0..<3 {
            XCTAssertTrue(view.advance(0.28 * 2.4))
            XCTAssertEqual(offset(of: view), -24, accuracy: 0.1)
            XCTAssertTrue(view.advance(0.32 * 2.4))
            XCTAssertEqual(offset(of: view), -12, accuracy: 0.1)
            _ = view.advance(0.4 * 2.4)
        }

        XCTAssertFalse(view.advance(0.28 * 2.4))
        XCTAssertEqual(offset(of: view), -12, accuracy: 0.1)
    }

    func testTheIconStopsUnderThePointer() throws {
        let view = makeView()
        view.arrow = .right
        view.startPulling()
        view.advance(1 + 0.14 * 2.4)
        let held = offset(of: view)
        XCTAssertGreaterThan(held, 12)

        view.icon.mouseEntered(with: try pointer(.mouseEntered))
        XCTAssertFalse(view.advance(0.14 * 2.4))
        XCTAssertEqual(offset(of: view), held)

        view.icon.mouseExited(with: try pointer(.mouseExited))
        XCTAssertTrue(view.advance(0.14 * 2.4))
        XCTAssertEqual(offset(of: view), 24, accuracy: 0.1)
    }

    func testTheIconDoesNotMoveWithReduceMotion() {
        let view = makeView(isCalm: true)
        view.arrow = .left
        view.startPulling()

        XCTAssertFalse(view.advance(1 + 0.28 * 2.4))
        XCTAssertEqual(offset(of: view), -12)
    }

    func testOnlyTheFirstWordsComeWithMotion() {
        for step in [PermissionGuideView.Step.turnOn, .oldEntry, .granted] {
            let view = makeView()
            view.arrow = .left
            view.startPulling()
            view.advance(1 + 0.28 * 2.4)

            view.step = step

            XCTAssertFalse(view.advance(0.1), "\(step)")
            XCTAssertEqual(offset(of: view), step == .granted ? 0 : -12, "\(step)")
        }
    }

    private func pointer(_ type: NSEvent.EventType) throws -> NSEvent {
        try XCTUnwrap(NSEvent.enterExitEvent(
            with: type,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            eventNumber: 0,
            trackingNumber: 0,
            userData: nil
        ))
    }

    // MARK: - The app

    func testTheTileCarriesTheRunningApp() {
        let view = makeView()
        let icon = view.icon

        XCTAssertEqual(icon.pasteboardItem().string(forType: .fileURL), appURL.absoluteString)
        XCTAssertEqual(icon.accessibilityLabel(), "MISN New Design")
        XCTAssertEqual(icon.accessibilityHelp(), Self.arguments(.accessibility)["drag"])
        XCTAssertFalse(icon.mouseDownCanMoveWindow)
        XCTAssertTrue(view.hitTest(NSPoint(x: 120, y: 86)) === icon)
        // The room of its shadow is not the tile.
        XCTAssertTrue(view.hitTest(NSPoint(x: 56, y: 86)) === view)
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
        let (_, panel) = try show()
        XCTAssertEqual(presented, [])

        try timers.place(after: 4)

        XCTAssertEqual(presented, [panel])
        XCTAssertTrue(frames.isEmpty)
    }

    func testComesWithoutAWindowOfSystemSettings() throws {
        let (_, panel) = try show(placeLimit: 0.5)

        try timers.place(after: 5)

        XCTAssertEqual(presented, [panel])
        XCTAssertEqual(looks, 5)
    }

    func testMovesBesideAWindowOfSystemSettingsThatComesLate() throws {
        let (_, panel) = try show(placeLimit: 0.5)
        try timers.place(after: 5)
        let corner = panel.frame.origin

        settings = NSRect(x: 100, y: 200, width: 700, height: 500)
        try timers.checkAccess()
        XCTAssertEqual(panel.frame.origin, corner)
        try timers.checkAccess()

        XCTAssertEqual(panel.frame.origin, NSPoint(x: 816, y: 700 - panel.frame.height))
    }

    func testStaysWhereTheUserHasPutItWhenSystemSettingsComesLate() throws {
        let (_, panel) = try show(placeLimit: 0.5)
        try timers.place(after: 5)
        panel.setFrameOrigin(NSPoint(x: 40, y: 50))

        settings = NSRect(x: 100, y: 200, width: 700, height: 500)
        let view = try view(of: panel)
        try timers.checkAccess()
        try timers.checkAccess()
        XCTAssertEqual(view.arrow, .right)

        XCTAssertEqual(panel.frame.origin, NSPoint(x: 40, y: 50))
    }

    // MARK: - Going away

    func testSaysThatThePermissionIsThereAndThenGoes() throws {
        for permission in Self.permissions {
            hasAccess = false
            let (controller, panel, view) = try showBesideSettings(permission)
            view.link.performClick(nil)
            let top = panel.frame.maxY

            hasAccess = true
            try timers.checkAccess()

            // Dart hears of it at once.
            XCTAssertEqual(grants, closings + 1)
            XCTAssertNotNil(controller.panel)
            XCTAssertEqual(view.words, Self.arguments(permission)["granted"])
            XCTAssertEqual(panel.frame.maxY, top)
            XCTAssertEqual(offset(of: view), 0)
            drag(view, to: onSettings)
            XCTAssertEqual(view.step, .granted)

            XCTAssertFalse(try XCTUnwrap(timers.access).isValid)
            let close = try XCTUnwrap(timers.close)
            XCTAssertTrue(close.isValid)
            close.fire()
            XCTAssertFalse(close.isValid)
            XCTAssertNil(controller.panel)
        }
        XCTAssertEqual(grants, 2)
        XCTAssertEqual(closings, 2)
    }

    func testGoesAtOnceWhenThePermissionIsThereBeforeItHasCome() throws {
        let (controller, _) = try show(.screenRecording)

        hasAccess = true
        try timers.checkAccess()

        XCTAssertFalse(try XCTUnwrap(timers.placement).isValid)
        XCTAssertFalse(try XCTUnwrap(timers.access).isValid)
        XCTAssertNil(timers.close)
        XCTAssertNil(controller.panel)
        XCTAssertEqual(presented, [])
        XCTAssertEqual(grants, 1)
        XCTAssertEqual(closings, 1)
    }

    /// A click can start a nested event loop. Neither dispatch may give
    /// the panel the keyboard, even while the inner event is returning.
    private func dispatchMouse(
        _ event: NSEvent,
        in panel: GuidePanel,
        _ what: String,
        action: () -> Void = {}
    ) throws {
        let nested = try mouseEvent(.rightMouseDown, at: event.locationInWindow, in: panel)
        XCTAssertTrue(panel.canBecomeKey, what)
        var delivered = false
        panel.dispatch(event) {
            XCTAssertFalse(panel.canBecomeKey, what)
            panel.dispatch(nested) {
                XCTAssertFalse(panel.canBecomeKey, what)
                delivered = true
            }
            XCTAssertFalse(panel.canBecomeKey, what)
            action()
        }
        XCTAssertTrue(delivered, what)
        XCTAssertTrue(panel.canBecomeKey, what)
        XCTAssertFalse(panel.isKeyWindow, what)
        XCTAssertFalse(panel.isVisible, what)
        XCTAssertFalse(NSApp.isActive, what)
    }

    func testNoClickOrDragGivesItTheKeyboardInAnyStep() throws {
        for permission in Self.permissions {
            for step in Self.steps {
                for spot in Spot.allCases {
                    // The icon's dragging session is simulated separately.
                    for isDrag in spot == .icon ? [false] : [false, true] {
                        try checkMouse(permission, step: step, spot: spot, isDrag: isDrag)
                    }
                }
            }
        }
    }

    private func checkMouse(
        _ permission: GuidedPermission,
        step: PermissionGuideView.Step,
        spot: Spot,
        isDrag: Bool
    ) throws {
        let what = "\(permission), \(step), \(spot), drag: \(isDrag)"
        let (controller, panel, view) = try showHiddenGuide(permission, step: step)
        defer { controller.close() }
        let start = point(of: spot, in: panel, view)
        let down = try mouseEvent(.leftMouseDown, at: start, in: panel)
        try dispatchMouse(down, in: panel, what)
        var end = start
        if isDrag {
            end.x += 20
            let drag = try mouseEvent(.leftMouseDragged, at: end, in: panel)
            try dispatchMouse(drag, in: panel, what)
        }
        let up = try mouseEvent(.leftMouseUp, at: end, in: panel)
        let parent = try XCTUnwrap(view.superview)
        try dispatchMouse(up, in: panel, what) {
            guard spot == .link, !isDrag else { return }
            let hit = view.hitTest(parent.convert(start, from: nil))
            if step == .start || step == .turnOn {
                XCTAssertTrue(hit === view.link, what)
                view.link.mouseUp(with: up)
                XCTAssertEqual(view.step, .oldEntry, what)
            } else {
                XCTAssertFalse(hit === view.link, what)
            }
        }
    }

    func testAnAcceptedDropDoesNotMakeThePanelKey() throws {
        for permission in Self.permissions {
            let (controller, panel, view) = try showBesideSettings(permission)

            drag(view, to: onSettings)

            XCTAssertEqual(view.step, .turnOn)
            XCTAssertFalse(panel.isKeyWindow)
            XCTAssertFalse(NSApp.isActive)
            controller.close()
        }
    }

    func testAClickOnTheRedButtonClosesItWithoutTheKeyboard() throws {
        for permission in Self.permissions {
            let (controller, panel, _) = try showBesideSettings(permission)
            let button = try XCTUnwrap(panel.standardWindowButton(.closeButton))
            let middle = button.convert(
                NSPoint(x: button.bounds.midX, y: button.bounds.midY),
                to: nil
            )

            let down = try mouseEvent(.leftMouseDown, at: middle, in: panel)
            try dispatchMouse(down, in: panel, "close") {
                button.performClick(nil)
            }

            XCTAssertNil(controller.panel)
            XCTAssertFalse(NSApp.isActive)
        }
        XCTAssertEqual(dismissals, 2)
    }

    /// The keys of macOS that move between windows, and VoiceOver, make a window
    /// key without a click.
    func testWithoutAClickItTakesTheKeyboardAndItsKeysWork() throws {
        let (controller, panel, view) = try showBesideSettings()
        drag(view, to: onSettings)
        let title = point(of: .titleBar, in: panel, view)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            try dispatchMouse(mouseEvent(type, at: title, in: panel), in: panel, "title bar")
        }

        XCTAssertTrue(panel.initialFirstResponder === view.link)
        hasKeyboard = true
        panel.focusInitialResponder()

        XCTAssertTrue(panel.firstResponder === view.link)
        XCTAssertTrue(view.link.hasRing)
        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertEqual(view.step, .oldEntry)
        panel.sendEvent(try key("\u{1b}", code: 53, in: panel))
        XCTAssertNil(controller.panel)
        XCTAssertEqual(dismissals, 1)
    }

    func testALinkThatStaysKeepsTheKeyboardAfterADrop() throws {
        let (_, panel, view) = try showBesideSettings()
        hasKeyboard = true
        panel.focusInitialResponder()
        XCTAssertTrue(panel.firstResponder === view.link)

        drag(view, to: onSettings)

        XCTAssertEqual(view.step, .turnOn)
        XCTAssertTrue(panel.firstResponder === view.link)

        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertEqual(view.step, .oldEntry)
        XCTAssertFalse(panel.firstResponder === view.link)
        XCTAssertFalse(view.link.hasRing)

        // The link comes back, and with it the focus.
        drag(view, to: onSettings)
        XCTAssertTrue(panel.firstResponder === view.link)
        XCTAssertTrue(view.link.hasRing)
    }

    func testReturningLinkLeavesFocusAloneWithoutTheKeyboard() throws {
        let (_, panel, view) = try showBesideSettings()
        view.link.performClick(nil)
        XCTAssertTrue(view.link.isHidden)

        drag(view, to: onSettings)

        XCTAssertFalse(view.link.isHidden)
        XCTAssertFalse(panel.firstResponder === view.link)
        XCTAssertFalse(view.link.hasRing)
    }

    func testOnlyTheUserDismissesIt() throws {
        let (byButton, first) = try show()
        try XCTUnwrap(first.standardWindowButton(.closeButton)).performClick(nil)
        XCTAssertNil(byButton.panel)
        XCTAssertEqual(dismissals, 1)

        let (byApp, _) = try show()
        byApp.close()

        let (afterGrant, panel, view) = try showBesideSettings()
        hasAccess = true
        try timers.checkAccess()
        XCTAssertEqual(view.step, .granted)
        let delayedClose = try XCTUnwrap(timers.close)
        try XCTUnwrap(panel.standardWindowButton(.closeButton)).performClick(nil)
        XCTAssertNil(afterGrant.panel)
        XCTAssertFalse(delayedClose.isValid)

        XCTAssertEqual(closings, 3)
        XCTAssertEqual(dismissals, 1)
    }

    func testReturnOpensTheHelpAndEscapeCloses() throws {
        let (controller, panel, view) = try showBesideSettings()
        panel.makeFirstResponder(panel.initialFirstResponder)

        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertEqual(view.step, .oldEntry)

        panel.sendEvent(try key("\u{1b}", code: 53, in: panel))
        XCTAssertNil(controller.panel)
        XCTAssertEqual(grants, 0)
        XCTAssertEqual(closings, 1)
    }

    func testEscapeClosesInTheFirstState() throws {
        let (controller, panel, view) = try showBesideSettings()
        XCTAssertEqual(view.step, .start)

        panel.sendEvent(try key("\u{1b}", code: 53, in: panel))

        XCTAssertNil(controller.panel)
        XCTAssertEqual(grants, 0)
        XCTAssertEqual(closings, 1)
    }

    func testEscapeClosesAfterTheLinkHasLostTheFocus() throws {
        let (controller, panel, view) = try showBesideSettings()
        panel.makeFirstResponder(view.link)
        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertEqual(view.step, .oldEntry)
        panel.makeFirstResponder(nil)

        panel.sendEvent(try key("\u{1b}", code: 53, in: panel))

        XCTAssertNil(controller.panel)
        XCTAssertEqual(closings, 1)
    }

    func testEscapeWithModifiersKeepsItOpen() throws {
        let (controller, panel) = try show()

        for modifiers: NSEvent.ModifierFlags in [.command, .option, .control, .shift] {
            panel.sendEvent(try key("\u{1b}", code: 53, in: panel, modifiers: modifiers))
        }

        XCTAssertNotNil(controller.panel)
        XCTAssertEqual(closings, 0)
    }

    func testTheRedButtonClosesWithoutAGrant() throws {
        for permission in Self.permissions {
            let (controller, panel) = try show(permission)

            try XCTUnwrap(panel.standardWindowButton(.closeButton)).performClick(nil)

            XCTAssertNil(controller.panel)
        }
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
        XCTAssertEqual(dismissals, 0)
    }

    func testAClosedGuideLooksForNothing() throws {
        let window = NSRect(x: 100, y: 100, width: 700, height: 500)
        frames = Array(repeating: nil, count: 3) + [window, window]
        let (controller, _) = try show()

        controller.close()
        let looks = (checks, frames.count)
        let access = try XCTUnwrap(timers.access)
        let placement = try XCTUnwrap(timers.placement)
        XCTAssertFalse(access.isValid)
        XCTAssertFalse(placement.isValid)
        access.fire()
        placement.fire()

        XCTAssertEqual(checks, looks.0)
        XCTAssertEqual(frames.count, looks.1)
        XCTAssertEqual(presented, [])
    }

    private func key(
        _ character: String,
        code: UInt16,
        in window: NSWindow,
        modifiers: NSEvent.ModifierFlags = []
    ) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: modifiers,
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
                        let name = [
                            "\(permission)",
                            language,
                            String(Int((scale * 14).rounded())),
                            theme == .aqua ? "light" : "dark"
                        ].joined(separator: "-")
                        try draw(
                            permission,
                            language,
                            scale: scale,
                            theme: theme,
                            into: shouldWrite ? folder : nil,
                            as: name
                        )
                    }
                }
            }
        }
    }

    /// Draws the window in every step, and while the app is on its way.
    private func draw(
        _ permission: GuidedPermission,
        _ language: String,
        scale: CGFloat,
        theme: NSAppearance.Name,
        into folder: URL?,
        as name: String
    ) throws {
        let (controller, panel) = try show(permission, language)
        panel.appearance = NSAppearance(named: theme)
        // The test host is the app, with its icon and name.
        let content = makeView(
            permission,
            language,
            scale: scale,
            appURL: Bundle.main.bundleURL
        )
        // As the controller does it: the window takes the size of the view first.
        panel.setContentSize(content.frame.size)
        panel.contentView = content
        // System Settings is usually left of the guide.
        content.arrow = .left
        let palette = WindowPalette.matching(panel.effectiveAppearance)
        let pictures: [(String, PermissionGuideView.Step, CGFloat, GuideArrow)] = [
            ("start", .start, 1, .left),
            ("dragging", .start, 0, .left),
            ("turn-on", .turnOn, 1, .left),
            ("old-entry", .oldEntry, 1, .left),
            ("granted", .granted, 1, .left),
            ("right", .start, 1, .right)
        ]
        for (kind, step, alpha, side) in pictures {
            content.step = step
            content.arrow = side
            content.icon.alphaValue = alpha
            panel.setContentSize(content.frame.size)
            content.setFrameOrigin(.zero)
            let picture = try XCTUnwrap(content.superview).picture()
            XCTAssertTrue(picture.shows(palette.raised, at: NSPoint(x: 120, y: 8)), name)
            guard let folder else { continue }
            try XCTUnwrap(picture.representation(using: .png, properties: [:]))
                .write(to: folder.appendingPathComponent("\(name)-\(kind).png"))
        }
        controller.close()
    }
}
