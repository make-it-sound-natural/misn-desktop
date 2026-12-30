import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

private final class FakeStatusItem: StatusItem {
    let button: NSStatusBarButton? = NSStatusBarButton(frame: .zero)
    var menu: NSMenu?
}

private final class CountingStatusItemFactory: StatusItemFactory {
    private(set) var creationCount = 0
    private(set) weak var item: FakeStatusItem?

    func makeStatusItem() -> StatusItem {
        creationCount += 1
        let item = FakeStatusItem()
        self.item = item
        return item
    }
}

final class AppWindowLifecycleControllerTests: XCTestCase {
    private let autosaveName = "RunnerTests-\(UUID().uuidString)"
    private let factory = CountingStatusItemFactory()
    private var window: SpyWindow!
    private var controller: AppWindowLifecycleController!

    override func setUp() {
        super.setUp()
        window = SpyWindow()
        controller = AppWindowLifecycleController(
            activate: window.activate,
            findWindow: {
                XCTFail("Expected the configured window")
                return nil
            },
            autosaveName: autosaveName,
            statusItemFactory: factory
        )
    }

    override func tearDown() {
        window.delegate = nil
        window.close()
        window = nil
        controller = nil
        NSWindow.removeFrame(usingName: autosaveName)
        super.tearDown()
    }

    func testGeometryDefaultFrameUsesTwoPanelWidthWhenSpaceAllows() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)

        let frame = MainWindowGeometry.defaultFrame(
            visibleFrames: [visibleFrame]
        )

        XCTAssertEqual(
            frame.width,
            MainWindowGeometry.defaultFrameSize.width,
            accuracy: 0.1
        )
        XCTAssertEqual(
            frame.height,
            MainWindowGeometry.defaultFrameSize.height,
            accuracy: 0.1
        )
        XCTAssertEqual(frame.midX, visibleFrame.midX, accuracy: 0.1)
        XCTAssertEqual(frame.midY, visibleFrame.midY, accuracy: 0.1)
    }

    func testGeometryKeepsValidCompactSavedFrame() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        // Narrower than the default but still at or above the minimum, so it
        // must be preserved rather than grown.
        let compactFrame = NSRect(x: 120, y: 120, width: 1000, height: 620)

        let repaired = MainWindowGeometry.repairedFrame(
            compactFrame,
            visibleFrames: [visibleFrame]
        )

        XCTAssertTrue(repaired.equalTo(compactFrame))
    }

    func testGeometryExpandsTooSmallSavedFrameToAbsoluteMinimum() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let tooSmallFrame = NSRect(x: 120, y: 120, width: 420, height: 320)

        let repaired = MainWindowGeometry.repairedFrame(
            tooSmallFrame,
            visibleFrames: [visibleFrame]
        )

        XCTAssertEqual(
            repaired.width,
            MainWindowGeometry.minimumFrameSize.width,
            accuracy: 0.1
        )
        XCTAssertEqual(
            repaired.height,
            MainWindowGeometry.minimumFrameSize.height,
            accuracy: 0.1
        )
    }

    func testGeometryMovesOffscreenFrameIntoVisibleFrame() {
        let visibleFrame = NSRect(x: 0, y: 0, width: 1440, height: 900)
        let offscreenFrame = NSRect(x: 2_000, y: 2_000, width: 820, height: 620)

        let repaired = MainWindowGeometry.repairedFrame(
            offscreenFrame,
            visibleFrames: [visibleFrame]
        )
        let usableFrame = visibleFrame.insetBy(
            dx: MainWindowGeometry.screenInset,
            dy: MainWindowGeometry.screenInset
        )

        XCTAssertTrue(usableFrame.contains(repaired))
    }

    func testConfigureSetsWindowMinimumSizeAndAutosaveName() {
        controller.configure(window: window)

        XCTAssertEqual(window.minSize, MainWindowGeometry.minimumFrameSize)
        XCTAssertEqual(window.frameAutosaveName, autosaveName)
        XCTAssertGreaterThanOrEqual(
            window.frame.width,
            MainWindowGeometry.minimumFrameSize.width
        )
        XCTAssertGreaterThanOrEqual(
            window.frame.height,
            MainWindowGeometry.minimumFrameSize.height
        )
    }

    func testWindowShouldCloseHidesWindowAndKeepsItAlive() {
        window.isReleasedWhenClosed = true
        controller.configure(window: window)
        window.isShown = true

        let shouldClose = controller.windowShouldClose(window)

        XCTAssertFalse(shouldClose)
        XCTAssertEqual(window.asked, [.hide])
        XCTAssertFalse(window.isVisible)
        XCTAssertFalse(window.isReleasedWhenClosed)
        XCTAssertTrue(window.delegate === controller)
    }

    func testShowWindowRestoresHiddenWindow() {
        controller.configure(window: window)

        controller.showWindow()

        XCTAssertEqual(window.asked, [.activate, .keyAndFront])
        XCTAssertTrue(window.isVisible)
    }

    func testRestoresMinimizedWindowBeforeActivation() {
        controller.configure(window: window)
        window.isMinimized = true

        controller.showWindow()

        XCTAssertEqual(window.asked, [.restore, .activate, .keyAndFront])
        XCTAssertFalse(window.isMiniaturized)
        XCTAssertTrue(window.isShown)
    }

    func testOpenLooksUpAnUnconfiguredWindowBeforeActivating() {
        var found: SpyWindow?
        let controller = AppWindowLifecycleController(
            activate: window.activate,
            findWindow: { found },
            autosaveName: autosaveName,
            statusItemFactory: factory
        )
        controller.openFromStatusItem(nil)
        XCTAssertTrue(window.asked.isEmpty)

        found = window
        controller.openFromStatusItem(nil)
        XCTAssertEqual(window.asked, [.activate, .keyAndFront])
    }

    func testTheBubbleIsNotTheWindowOfTheApp() {
        let window = MainFlutterWindow(
            contentRect: .zero, styleMask: .titled, backing: .buffered, defer: true
        )
        window.isReleasedWhenClosed = false

        XCTAssertNil(
            AppWindowLifecycleController.mainWindow(among: [StatusBubble.shared])
        )
        XCTAssertTrue(
            AppWindowLifecycleController.mainWindow(among: [StatusBubble.shared, window])
                === window
        )
    }

    func testShouldNotTerminateAfterLastWindowClosed() {
        XCTAssertFalse(controller.shouldTerminateAfterLastWindowClosed())
    }

    func testHandleReopenShowsHiddenWindow() {
        controller.configure(window: window)

        let handled = controller.handleReopen(hasVisibleWindows: false)

        XCTAssertTrue(handled)
        XCTAssertEqual(window.asked, [.activate, .keyAndFront])
        XCTAssertTrue(window.isVisible)
    }

    func testHandleReopenFocusesExistingVisibleWindow() {
        controller.configure(window: window)
        window.isShown = true

        let handled = controller.handleReopen(hasVisibleWindows: true)

        XCTAssertTrue(handled)
        XCTAssertEqual(window.asked, [.activate, .keyAndFront])
        XCTAssertTrue(window.isVisible)
    }

    func testMenuBarStringsResolveToUserFacingLabels() {
        XCTAssertEqual(MenuBarStrings.openTitle, "Open")
        XCTAssertEqual(MenuBarStrings.quitTitle, "Quit")
        XCTAssertNotEqual(MenuBarStrings.openTitle, "MenuBar.Open")
        XCTAssertNotEqual(MenuBarStrings.quitTitle, "MenuBar.Quit")
    }

    func testStatusItemInstallsOnceWithOpenAndQuitMenuItems() throws {
        controller.configure(window: window)
        controller.configure(window: window)

        XCTAssertEqual(factory.creationCount, 1)
        let item = try XCTUnwrap(factory.item)
        let menu = try XCTUnwrap(item.menu)
        XCTAssertEqual(menu.items.map(\.title), [
            "Open",
            "",
            "Quit",
        ])
        XCTAssertEqual(
            menu.items[0].action,
            #selector(AppWindowLifecycleController.openFromStatusItem(_:))
        )
        XCTAssertTrue(menu.items[0].target === controller)
        XCTAssertEqual(
            menu.items[2].action,
            #selector(AppWindowLifecycleController.quitFromStatusItem(_:))
        )
        XCTAssertTrue(menu.items[2].target === controller)
    }

    func testStatusItemConfiguresVisibleButton() throws {
        controller.configure(window: window)

        let item = try XCTUnwrap(factory.item)
        let button = try XCTUnwrap(item.button)
        XCTAssertNotNil(button.image)
        XCTAssertTrue(button.image?.isTemplate ?? false)
        XCTAssertEqual(button.title, "")
        XCTAssertEqual(button.imagePosition, .imageOnly)
        XCTAssertEqual(button.imageScaling, .scaleProportionallyDown)
        XCTAssertEqual(button.toolTip, AppDefaults.appName)
    }

    func testMenuBarIconFallbackIsTemplateSizedImage() {
        let image = MenuBarIcon.makeImage()

        XCTAssertEqual(image.size, NSSize(width: 18, height: 18))
        XCTAssertTrue(image.isTemplate)
    }
}
