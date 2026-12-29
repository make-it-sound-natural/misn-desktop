import AppKit

/// The small window from which the app is pulled into a list of System
/// Settings.
///
/// It waits for nobody: the user works in System Settings meanwhile. It goes
/// when macOS has given the permission, when it is closed, or when System
/// Settings quits.
final class PermissionGuideController: NSObject, NSWindowDelegate {
    /// How often it looks, and for how long it waits for System Settings.
    struct Timing {
        var placeInterval: TimeInterval = 0.1
        var placeLimit: TimeInterval = 3
        var accessInterval: TimeInterval = 1
    }

    let permission: GuidedPermission

    private let text: PermissionGuideText
    private let appURL: URL
    private let hasAccess: () -> Bool
    private let settingsFrame: () -> NSRect?
    private let settingsBundleIdentifier: String
    private let notifications: NotificationCenter
    private let timing: Timing
    private let present: (NSPanel) -> Void
    private let onGranted: () -> Void
    private let onClose: () -> Void

    private(set) var panel: GuidePanel?
    private var isPresented = false
    private var placeTimer: Timer?
    private var accessTimer: Timer?
    private var quitObserver: NSObjectProtocol?

    /// Without `hasAccess` it asks macOS about `permission`.
    init(
        permission: GuidedPermission,
        text: PermissionGuideText,
        appURL: URL = Bundle.main.bundleURL,
        hasAccess: (() -> Bool)? = nil,
        settingsFrame: @escaping () -> NSRect? = GuidePlacement.settingsFrame,
        settingsBundleIdentifier: String = GuidePlacement.settingsBundleIdentifier,
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter,
        timing: Timing = Timing(),
        present: @escaping (NSPanel) -> Void = { $0.orderFront(nil) },
        onGranted: @escaping () -> Void = {},
        onClose: @escaping () -> Void = {}
    ) {
        self.permission = permission
        self.text = text
        self.appURL = appURL
        self.hasAccess = hasAccess ?? { permission.hasAccess }
        self.settingsFrame = settingsFrame
        self.settingsBundleIdentifier = settingsBundleIdentifier
        self.notifications = notifications
        self.timing = timing
        self.present = present
        self.onGranted = onGranted
        self.onClose = onClose
    }

    /// Makes the guide. It comes to the screen once it knows where to stand.
    func show() {
        let panel = makePanel()
        self.panel = panel
        watchSettings()
        accessTimer = every(timing.accessInterval) { [weak self] in
            guard let self else { return }
            if self.hasAccess() {
                self.finishGranted()
            } else if self.isPresented {
                self.point(at: self.settingsFrame())
            }
        }
        waitForPlace()
    }

    func close() {
        panel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        placeTimer?.invalidate()
        accessTimer?.invalidate()
        if let quitObserver {
            notifications.removeObserver(quitObserver)
        }
        quitObserver = nil
        panel = nil
        onClose()
    }

    // MARK: - The window

    private func makePanel() -> GuidePanel {
        let content = PermissionGuideView(
            text: text,
            appURL: appURL,
            scale: StatusBubble.shared.textScale
        )
        // A click in it leaves System Settings in front, and the app where it
        // was.
        let panel = GuidePanel(
            contentRect: content.frame,
            styleMask: [.titled, .closable, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = text.title
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .participatesInCycle]
        panel.delegate = self
        panel.isMovableByWindowBackground = true
        WindowTitleBar.clear(panel)
        // The two that do nothing here would only be grey.
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.setContentSize(content.frame.size)
        panel.contentView = content
        panel.initialFirstResponder = content.checkAgain
        content.closeButton.onPress = { [weak self] in self?.close() }
        content.closeButton.keyEquivalent = "\u{1b}"
        content.checkAgain.onPress = { [weak self, weak content] in
            guard let self else { return }
            if self.hasAccess() {
                self.finishGranted()
            } else {
                content?.showStillMissing()
            }
        }
        content.checkAgain.keyEquivalent = "\r"
        return panel
    }

    private func finishGranted() {
        announce(text.granted)
        close()
        onGranted()
    }

    private func announce(_ words: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: words,
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
    }

    // MARK: - System Settings

    private func watchSettings() {
        quitObserver = notifications.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] notification in
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey]
                as? NSRunningApplication
            guard let self, app?.bundleIdentifier == self.settingsBundleIdentifier else { return }
            self.close()
        }
    }

    /// The window of System Settings moves while it opens. The guide goes
    /// beside it once two looks agree, and stays there.
    private func waitForPlace() {
        var last: NSRect?
        var looksLeft = Int((timing.placeLimit / timing.placeInterval).rounded())
        placeTimer = every(timing.placeInterval) { [weak self] in
            guard let self else { return }
            let found = self.settingsFrame()
            looksLeft -= 1
            let isSettled = found != nil && found == last
            last = found
            guard isSettled || looksLeft <= 0 else { return }
            self.placeTimer?.invalidate()
            self.arrive(beside: found)
        }
    }

    private func arrive(beside settings: NSRect?) {
        guard let panel else { return }
        if let visible = GuidePlacement.visibleFrame(for: settings) {
            panel.setFrameOrigin(GuidePlacement.origin(
                of: panel.frame.size,
                beside: settings,
                in: visible
            ))
        }
        point(at: settings)
        isPresented = true
        present(panel)
        let words = [text.drag, text.turnOn, text.reopen, text.oldEntryTitle, text.oldEntry]
        announce(words.compactMap { $0 }.joined(separator: " "))
    }

    /// Turns the arrow of the tile to the side where System Settings is now.
    private func point(at settings: NSRect?) {
        guard let panel, let content = panel.contentView as? PermissionGuideView else { return }
        content.tile.arrow = GuidePlacement.arrow(from: panel.frame, to: settings)
    }

    private func every(_ interval: TimeInterval, _ action: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
