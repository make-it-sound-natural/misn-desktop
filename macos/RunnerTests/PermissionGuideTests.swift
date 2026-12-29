import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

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

    /// Whether the test host can be put behind another app. A machine can have
    /// none that comes forward in its place, such as a runner of CI, and asking
    /// again would only wait again.
    private static var canLeaveFront = true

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

    /// A guide that has not looked for anything yet. The intervals are short,
    /// or long enough that the test does not see the timer.
    private func show(
        _ permission: GuidedPermission = .accessibility,
        _ language: String = "en",
        accessInterval: TimeInterval = 60,
        placeInterval: TimeInterval = 60,
        placeLimit: TimeInterval = 600,
        grantedPause: TimeInterval = 60
    ) throws -> (PermissionGuideController, GuidePanel) {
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
            timing: .init(
                placeInterval: placeInterval,
                placeLimit: placeLimit,
                accessInterval: accessInterval,
                grantedPause: grantedPause
            ),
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
        _ language: String = "en",
        accessInterval: TimeInterval = 60,
        grantedPause: TimeInterval = 60
    ) throws -> (PermissionGuideController, GuidePanel, PermissionGuideView) {
        settings = NSRect(x: 100, y: 200, width: 700, height: 500)
        presented = []
        let (controller, panel) = try show(
            permission,
            language,
            accessInterval: accessInterval,
            placeInterval: 0.02,
            grantedPause: grantedPause
        )
        waitUntilPresented()
        XCTAssertEqual(presented.last, panel)
        return (controller, panel, try view(of: panel))
    }

    /// Brings the guide to where a click can give it the keyboard, far beside
    /// the screens, so nobody sees it.
    private func orderBesideTheScreens(_ panel: GuidePanel) {
        screen = NSRect(x: -30_000, y: -2_000, width: 60_000, height: 5_000)
        panel.setFrameOrigin(NSPoint(x: -20_000, y: 100))
        panel.orderFrontRegardless()
        wait(0.3)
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

    private func mouse(
        _ type: NSEvent.EventType,
        at point: NSPoint,
        in panel: NSPanel
    ) throws {
        panel.sendEvent(try mouseEvent(type, at: point, in: panel))
    }

    /// A click on a button of the window. Some versions of macOS wait for the
    /// release in the queue while the press is handled, so it is there before.
    private func click(at point: NSPoint, in panel: NSPanel) throws {
        NSApp.postEvent(try mouseEvent(.leftMouseUp, at: point, in: panel), atStart: true)
        try mouse(.leftMouseDown, at: point, in: panel)
        XCTAssertFalse(panel.isKeyWindow)
        // Else it is still to be delivered.
        if let release = NSApp.nextEvent(
            matching: .leftMouseUp,
            until: nil,
            inMode: .default,
            dequeue: true
        ) {
            panel.sendEvent(release)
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

    /// A guide in `step`, where the mouse can give it the keyboard, while
    /// another app is in front, if the machine lets one come there.
    private func showBehindAnotherApp(
        _ permission: GuidedPermission,
        step: PermissionGuideView.Step
    ) throws -> (PermissionGuideController, GuidePanel, PermissionGuideView) {
        hasAccess = false
        let (controller, panel, view) = try showBesideSettings(
            permission,
            accessInterval: 0.02
        )
        orderBesideTheScreens(panel)
        switch step {
        case .start: break
        case .turnOn: drag(view, to: onSettings)
        case .oldEntry: view.link.performClick(nil)
        case .granted:
            hasAccess = true
            wait(until: { view.step == .granted })
        }
        XCTAssertEqual(view.step, step)
        leaveFront()
        XCTAssertFalse(panel.isKeyWindow)
        return (controller, panel, view)
    }

    private func leaveFront() {
        guard Self.canLeaveFront, NSApp.isActive else { return }
        // Finder always runs, and the app in front may hand its place to it.
        let finder = NSRunningApplication.runningApplications(
            withBundleIdentifier: "com.apple.finder"
        ).first
        if #available(macOS 14, *), let finder {
            NSApp.yieldActivation(to: finder)
            finder.activate()
        }
        NSApp.deactivate()
        wait(until: { !NSApp.isActive })
        Self.canLeaveFront = !NSApp.isActive
    }

    /// Only an app that was put behind can show that nothing brought it forward.
    /// The keyboard of the guide is checked wherever the app is.
    private func assertNotBroughtForward(_ what: String = "") {
        if Self.canLeaveFront {
            XCTAssertFalse(NSApp.isActive, what)
        }
    }

    private func view(of panel: NSPanel) throws -> PermissionGuideView {
        try XCTUnwrap(panel.contentView as? PermissionGuideView)
    }

    private func wait(_ time: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(time))
    }

    /// Waits for something that a timer does. The run loop of a busy test host
    /// can be late with it.
    private func wait(until isDone: () -> Bool) {
        let deadline = Date().addingTimeInterval(5)
        while !isDone(), Date() < deadline {
            wait(0.02)
        }
    }

    private func waitUntilPresented() {
        wait(until: { !presented.isEmpty })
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
            let (_, panel) = try show(permission, accessInterval: 0.02, placeInterval: 0.02)
            let view = try view(of: panel)
            wait(until: { view.arrow == .left })
            XCTAssertEqual(offset(of: view), -12)

            settings = Self.farRight
            wait(until: { view.arrow == .right })
            XCTAssertEqual(offset(of: view), 12)

            settings = nil
            wait(until: { view.arrow == nil })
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
        // Five looks in the 0.1 seconds that it waits.
        XCTAssertEqual(looks, 5)
    }

    func testMovesBesideAWindowOfSystemSettingsThatComesLate() throws {
        let (_, panel) = try show(accessInterval: 0.02, placeInterval: 0.02, placeLimit: 0.1)
        waitUntilPresented()
        let corner = panel.frame.origin

        settings = NSRect(x: 100, y: 200, width: 700, height: 500)
        wait(until: { panel.frame.origin != corner })

        XCTAssertEqual(panel.frame.origin, NSPoint(x: 816, y: 700 - panel.frame.height))
    }

    func testStaysWhereTheUserHasPutItWhenSystemSettingsComesLate() throws {
        let (_, panel) = try show(accessInterval: 0.02, placeInterval: 0.02, placeLimit: 0.1)
        waitUntilPresented()
        panel.setFrameOrigin(NSPoint(x: 40, y: 50))

        settings = NSRect(x: 100, y: 200, width: 700, height: 500)
        let view = try view(of: panel)
        wait(until: { view.arrow == .right })
        wait(0.1)

        XCTAssertEqual(panel.frame.origin, NSPoint(x: 40, y: 50))
    }

    // MARK: - Going away

    func testSaysThatThePermissionIsThereAndThenGoes() throws {
        for permission in Self.permissions {
            hasAccess = false
            let (controller, panel, view) = try showBesideSettings(
                permission,
                accessInterval: 0.02,
                grantedPause: 0.5
            )
            view.link.performClick(nil)
            let top = panel.frame.maxY

            hasAccess = true
            wait(until: { view.step == .granted })

            // Dart hears of it at once.
            XCTAssertEqual(grants, closings + 1)
            XCTAssertNotNil(controller.panel)
            XCTAssertEqual(view.words, Self.arguments(permission)["granted"])
            XCTAssertEqual(panel.frame.maxY, top)
            XCTAssertEqual(offset(of: view), 0)
            drag(view, to: onSettings)
            XCTAssertEqual(view.step, .granted)

            wait(until: { controller.panel == nil })
            XCTAssertNil(controller.panel)
        }
        XCTAssertEqual(grants, 2)
        XCTAssertEqual(closings, 2)
    }

    func testGoesAtOnceWhenThePermissionIsThereBeforeItHasCome() throws {
        let (controller, _) = try show(.screenRecording, accessInterval: 0.02)

        hasAccess = true
        wait(until: { controller.panel == nil })

        XCTAssertNil(controller.panel)
        XCTAssertEqual(presented, [])
        XCTAssertEqual(grants, 1)
        XCTAssertEqual(closings, 1)
    }

    /// Else what the user types for System Settings, such as a password, comes
    /// to this app.
    func testNoClickOrDragGivesItTheKeyboardInAnyStep() throws {
        let steps: [PermissionGuideView.Step] = [.start, .turnOn, .oldEntry, .granted]
        for permission in Self.permissions {
            for step in steps {
                for spot in Spot.allCases {
                    // A drag of the icon would begin a real one. The test below
                    // ends such a drag by hand.
                    for isDrag in spot == .icon ? [false] : [false, true] {
                        let what = "\(permission), \(step), \(spot), drag: \(isDrag)"
                        let (controller, panel, view) = try showBehindAnotherApp(
                            permission,
                            step: step
                        )
                        let start = point(of: spot, in: panel, view)
                        var events: [(NSEvent.EventType, NSPoint)] = [(.leftMouseDown, start)]
                        if isDrag {
                            let away = NSPoint(x: start.x + 20, y: start.y)
                            events.append((.leftMouseDragged, away))
                        }
                        events.append((.leftMouseUp, events[events.count - 1].1))
                        for (type, place) in events {
                            try mouse(type, at: place, in: panel)
                            XCTAssertFalse(panel.isKeyWindow, what)
                        }
                        wait(0.05)
                        XCTAssertFalse(panel.isKeyWindow, what)
                        assertNotBroughtForward(what)
                        if spot == .link, !isDrag, step == .start || step == .turnOn {
                            XCTAssertEqual(view.step, .oldEntry, "the link works: \(what)")
                        }
                        controller.close()
                    }
                }
            }
        }
    }

    func testAnAcceptedDropDoesNotMakeThePanelKey() throws {
        for permission in Self.permissions {
            let (controller, panel, view) = try showBehindAnotherApp(permission, step: .start)

            drag(view, to: onSettings)

            XCTAssertEqual(view.step, .turnOn)
            XCTAssertFalse(panel.isKeyWindow)
            assertNotBroughtForward()
            controller.close()
        }
    }

    func testAClickOnTheRedButtonClosesItWithoutTheKeyboard() throws {
        for permission in Self.permissions {
            let (controller, panel, _) = try showBehindAnotherApp(permission, step: .start)
            let button = try XCTUnwrap(panel.standardWindowButton(.closeButton))
            let middle = button.convert(
                NSPoint(x: button.bounds.midX, y: button.bounds.midY),
                to: nil
            )

            try click(at: middle, in: panel)

            wait(until: { controller.panel == nil })
            XCTAssertNil(controller.panel)
            assertNotBroughtForward()
        }
        XCTAssertEqual(dismissals, 2)
    }

    /// The keys of macOS that move between windows, and VoiceOver, make a window
    /// key without a click.
    func testWithoutAClickItTakesTheKeyboardAndItsKeysWork() throws {
        let (controller, panel, view) = try showBesideSettings()
        orderBesideTheScreens(panel)
        drag(view, to: NSPoint(x: 400, y: 400))
        // A click before does not stand in the way of the keys.
        try mouse(.leftMouseDown, at: point(of: .titleBar, in: panel, view), in: panel)
        try mouse(.leftMouseUp, at: point(of: .titleBar, in: panel, view), in: panel)
        XCTAssertFalse(panel.isKeyWindow)

        panel.makeKey()

        XCTAssertTrue(panel.isKeyWindow)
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
        orderBesideTheScreens(panel)
        panel.makeKey()
        XCTAssertTrue(panel.firstResponder === view.link)

        drag(view, to: onSettings)

        XCTAssertEqual(view.step, .turnOn)
        XCTAssertTrue(panel.firstResponder === view.link)

        panel.sendEvent(try key("\r", code: 36, in: panel))
        XCTAssertEqual(view.step, .oldEntry)
        XCTAssertFalse(panel.firstResponder === view.link)

        // The link comes back, and with it the focus.
        drag(view, to: onSettings)
        XCTAssertTrue(panel.firstResponder === view.link)
        XCTAssertTrue(view.link.hasRing)
    }

    func testOnlyTheUserDismissesIt() throws {
        let (byButton, first) = try show()
        try XCTUnwrap(first.standardWindowButton(.closeButton)).performClick(nil)
        XCTAssertNil(byButton.panel)
        XCTAssertEqual(dismissals, 1)

        let (byApp, _) = try show()
        byApp.close()

        let (afterGrant, panel, view) = try showBesideSettings(accessInterval: 0.02)
        hasAccess = true
        wait(until: { view.step == .granted })
        try XCTUnwrap(panel.standardWindowButton(.closeButton)).performClick(nil)
        XCTAssertNil(afterGrant.panel)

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
        let (controller, _) = try show(accessInterval: 0.02, placeInterval: 0.02)

        controller.close()
        let looks = (checks, frames.count)
        wait(0.2)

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
