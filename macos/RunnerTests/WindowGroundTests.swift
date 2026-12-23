import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// What lies behind the page has the colour of the page.
final class WindowGroundTests: XCTestCase {
    private var window: NSWindow!
    private var themeBefore: NSAppearance?

    override func setUp() {
        super.setUp()
        themeBefore = NSApp.appearance
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
    }

    override func tearDown() {
        NSApp.appearance = themeBefore
        window = nil
        super.tearDown()
    }

    func testFollowsTheThemeOfTheApp() {
        NSApp.appearance = NSAppearance(named: .aqua)
        var painted: [NSColor] = []
        let ground = WindowGround(of: window) { painted.append($0) }

        XCTAssertEqual(painted.last, WindowPalette.light.page)
        XCTAssertEqual(window.backgroundColor, WindowPalette.light.page)

        NSApp.appearance = NSAppearance(named: .darkAqua)

        XCTAssertEqual(painted.last, WindowPalette.dark.page)
        XCTAssertEqual(window.backgroundColor, WindowPalette.dark.page)
        withExtendedLifetime(ground) {}
    }

    func testTheThemeOfTheLastRunComesBack() throws {
        let name = "WindowGroundTests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }

        XCTAssertNil(LastTheme.appearance(in: defaults))

        LastTheme.keep("dark", in: defaults)
        XCTAssertEqual(LastTheme.appearance(in: defaults)?.name, .darkAqua)

        LastTheme.keep("light", in: defaults)
        XCTAssertEqual(LastTheme.appearance(in: defaults)?.name, .aqua)

        LastTheme.keep("system", in: defaults)
        XCTAssertNil(LastTheme.appearance(in: defaults))
    }
}
