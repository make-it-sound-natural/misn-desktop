import AppKit

/// The small window from which the app is pulled into the Accessibility list.
///
/// It waits for nobody: the user works in System Settings meanwhile. It goes
/// when macOS has given the permission, when it is closed, or when System
/// Settings quits.
final class AccessibilityPermissionGuideController: NSObject, NSWindowDelegate {
    /// How often it looks, and for how long it waits for System Settings.
    struct Timing {
        var placeInterval: TimeInterval = 0.1
        var placeLimit: TimeInterval = 3
        var accessInterval: TimeInterval = 1
    }

    private let text: AccessibilityPermissionGuideText
    private let appURL: URL
    private let hasAccess: () -> Bool
    private let settingsFrame: () -> NSRect?
    private let settingsBundleIdentifier: String
    private let notifications: NotificationCenter
    private let timing: Timing
    private let present: (NSPanel) -> Void
    private let onClose: () -> Void

    private(set) var panel: GuidePanel?
    private var placeTimer: Timer?
    private var accessTimer: Timer?
    private var quitObserver: NSObjectProtocol?

    init(
        text: AccessibilityPermissionGuideText,
        appURL: URL = Bundle.main.bundleURL,
        hasAccess: @escaping () -> Bool = { AccessibilityPermissionProbe.status(prompt: false) },
        settingsFrame: @escaping () -> NSRect? = GuidePlacement.settingsFrame,
        settingsBundleIdentifier: String = GuidePlacement.settingsBundleIdentifier,
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter,
        timing: Timing = Timing(),
        present: @escaping (NSPanel) -> Void = { $0.orderFront(nil) },
        onClose: @escaping () -> Void = {}
    ) {
        self.text = text
        self.appURL = appURL
        self.hasAccess = hasAccess
        self.settingsFrame = settingsFrame
        self.settingsBundleIdentifier = settingsBundleIdentifier
        self.notifications = notifications
        self.timing = timing
        self.present = present
        self.onClose = onClose
    }

    /// Makes the guide. It comes to the screen once it knows where to stand.
    func show() {
        let panel = makePanel()
        self.panel = panel
        watchSettings()
        accessTimer = every(timing.accessInterval) { [weak self] in
            guard let self, self.hasAccess() else { return }
            self.finishGranted()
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
        let content = AccessibilityPermissionGuideView(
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
        panel.onEscape = { [weak self] in self?.close() }
        WindowTitleBar.clear(panel)
        panel.setContentSize(content.frame.size)
        panel.contentView = content
        panel.initialFirstResponder = content.checkAgain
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
        present(panel)
        announce("\(text.instruction) \(text.oldEntry)")
    }

    private func every(_ interval: TimeInterval, _ action: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in action() }
        RunLoop.main.add(timer, forMode: .common)
        return timer
    }
}
