import AppKit

/// A side of a guide, as it is on the screen whatever the language.
enum GuideArrow {
    case left, right
}

/// Where a guide stands beside the window of System Settings.
enum GuidePlacement {
    static let settingsBundleIdentifier = "com.apple.systempreferences"

    private static let gap: CGFloat = 16
    private static let screenMargin: CGFloat = 8

    /// The place of a guide of a `size` on the `visible` part of a screen. The
    /// list of System Settings is on its right, so that side comes first. With
    /// no room on either side, the guide goes to the left edge of the screen,
    /// away from the list. With no window, it goes to the top right.
    static func origin(of size: NSSize, beside settings: NSRect?, in visible: NSRect) -> NSPoint {
        let room = visible.insetBy(dx: screenMargin, dy: screenMargin)
        guard let settings else {
            return NSPoint(x: room.maxX - size.width, y: room.maxY - size.height)
        }
        var x = settings.maxX + gap
        if x + size.width > room.maxX {
            x = settings.minX - gap - size.width
        }
        if x < room.minX {
            x = room.minX
        }
        let y = max(room.minY, min(settings.maxY - size.height, room.maxY - size.height))
        return NSPoint(x: x, y: y)
    }

    /// The frame of a guide that takes another `height`. It grows downward,
    /// and goes up only as far as the `visible` part of its screen asks.
    static func frame(of guide: NSRect, height: CGFloat, in visible: NSRect) -> NSRect {
        let room = visible.insetBy(dx: screenMargin, dy: screenMargin)
        let y = max(room.minY, min(guide.maxY - height, room.maxY - height))
        return NSRect(x: guide.minX, y: y, width: guide.width, height: height)
    }

    /// The side of the `guide` on which System Settings stands, or nil without
    /// a window to point at.
    static func arrow(from guide: NSRect, to settings: NSRect?) -> GuideArrow? {
        settings.map { $0.midX < guide.midX ? .left : .right }
    }

    /// The visible part of the screen that shows most of `settings`. Without a
    /// window it is that of the main window.
    static func visibleFrame(for settings: NSRect?) -> NSRect? {
        let screens = NSScreen.screens
        let screen: NSScreen?
        if let settings {
            screen = screenShowing(most: settings, of: screens.map(\.frame)).map { screens[$0] }
        } else {
            screen = (NSApp.delegate as? AppDelegate)?.mainFlutterWindow?.screen
        }
        return (screen ?? NSScreen.main)?.visibleFrame
    }

    /// Which of the `screens` shows most of the `window`, or nil without one.
    static func screenShowing(most window: NSRect, of screens: [NSRect]) -> Int? {
        func shared(_ index: Int) -> CGFloat {
            let both = screens[index].intersection(window)
            return both.width * both.height
        }
        return screens.indices.max { shared($0) < shared($1) }
    }

    /// The window of System Settings, or nil while it shows none. macOS tells
    /// where windows are without any permission.
    static func settingsFrame() -> NSRect? {
        guard
            let app = NSRunningApplication
                .runningApplications(withBundleIdentifier: settingsBundleIdentifier).first,
            let windows = CGWindowListCopyWindowInfo(
                [.optionOnScreenOnly, .excludeDesktopElements],
                kCGNullWindowID
            ) as? [[String: Any]],
            let primary = NSScreen.screens.first
        else { return nil }
        // The list begins with the window in front.
        for window in windows {
            guard
                window[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                window[kCGWindowLayer as String] as? Int == 0,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { continue }
            return flipped(frame, primaryHeight: primary.frame.height)
        }
        return nil
    }

    /// Quartz counts from the top of the first screen, AppKit from its bottom.
    static func flipped(_ frame: CGRect, primaryHeight: CGFloat) -> NSRect {
        NSRect(
            x: frame.minX,
            y: primaryHeight - frame.maxY,
            width: frame.width,
            height: frame.height
        )
    }
}
