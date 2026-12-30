import AppKit

/// The small window from which the app is pulled into a list of System
/// Settings.
///
/// It waits for nobody: the user works in System Settings meanwhile. It goes
/// shortly after macOS has given the permission, when it is closed, or when
/// System Settings quits.
final class PermissionGuideController: NSObject, NSWindowDelegate {
    /// How often it looks, and for how long it waits for System Settings.
    struct Timing {
        var placeInterval: TimeInterval = 0.1
        var placeLimit: TimeInterval = 3
        var accessInterval: TimeInterval = 1
        /// How long it says that the permission is there.
        var grantedPause: TimeInterval = 1
    }

    static func schedule(_ timer: Timer) {
        RunLoop.main.add(timer, forMode: .common)
    }

    let permission: GuidedPermission

    private let text: PermissionGuideText
    private let appURL: URL
    private let hasAccess: () -> Bool
    private let settingsFrame: () -> NSRect?
    private let visibleFrame: (NSRect?) -> NSRect?
    private let settingsBundleIdentifier: String
    private let notifications: NotificationCenter
    private let timing: Timing
    private let scheduleTimer: (Timer) -> Void
    private let isKey: (GuidePanel) -> Bool
    private let present: (NSPanel) -> Void
    private let onGranted: () -> Void
    private let onClose: () -> Void
    private let onDismiss: () -> Void

    var announce: (String) -> Void = announceToVoiceOver
    private(set) var panel: GuidePanel?
    /// Whether the guide has done its work or the app takes it away. Else it is
    /// the user who closes it.
    private var isOver = false
    private var isPresented = false
    /// The top left corner at which it waits for a window of System Settings
    /// that has not come in time. Nil once it has a place beside one.
    private var waitingCorner: NSPoint?
    private var lastLook: NSRect?
    private var placeTimer: Timer?
    private var accessTimer: Timer?
    private var closeTimer: Timer?
    private var quitObserver: NSObjectProtocol?

    /// Without `hasAccess` it asks macOS about `permission`.
    init(
        permission: GuidedPermission,
        text: PermissionGuideText,
        appURL: URL = Bundle.main.bundleURL,
        hasAccess: (() -> Bool)? = nil,
        settingsFrame: @escaping () -> NSRect? = GuidePlacement.settingsFrame,
        visibleFrame: @escaping (NSRect?) -> NSRect? = GuidePlacement.visibleFrame,
        settingsBundleIdentifier: String = GuidePlacement.settingsBundleIdentifier,
        notifications: NotificationCenter = NSWorkspace.shared.notificationCenter,
        timing: Timing = Timing(),
        scheduleTimer: @escaping (Timer) -> Void = PermissionGuideController.schedule,
        isKey: @escaping (GuidePanel) -> Bool = { $0.isKeyWindow },
        present: @escaping (NSPanel) -> Void = { $0.orderFront(nil) },
        onGranted: @escaping () -> Void = {},
        onClose: @escaping () -> Void = {},
        onDismiss: @escaping () -> Void = {}
    ) {
        self.permission = permission
        self.text = text
        self.appURL = appURL
        self.hasAccess = hasAccess ?? { permission.hasAccess }
        self.settingsFrame = settingsFrame
        self.visibleFrame = visibleFrame
        self.settingsBundleIdentifier = settingsBundleIdentifier
        self.notifications = notifications
        self.timing = timing
        self.scheduleTimer = scheduleTimer
        self.isKey = isKey
        self.present = present
        self.onGranted = onGranted
        self.onClose = onClose
        self.onDismiss = onDismiss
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
                self.follow(self.settingsFrame())
            }
        }
        waitForPlace()
    }

    func close() {
        isOver = true
        panel?.close()
    }

    func windowWillClose(_ notification: Notification) {
        placeTimer?.invalidate()
        accessTimer?.invalidate()
        closeTimer?.invalidate()
        content?.stopPulling()
        if let quitObserver {
            notifications.removeObserver(quitObserver)
        }
        quitObserver = nil
        panel = nil
        if !isOver {
            onDismiss()
        }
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
        // The red button stands closer to the corner than in the main window.
        panel.toolbarStyle = .unifiedCompact
        // The two that do nothing here would only be grey.
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.setContentSize(content.frame.size)
        panel.contentView = content
        panel.initialFirstResponder = content.link
        content.link.onPress = { [weak self] in self?.say(.oldEntry) }
        content.icon.onDrop = { [weak self] point, operation in
            self?.dropped(at: point, operation: operation)
        }
        return panel
    }

    private var content: PermissionGuideView? {
        panel?.contentView as? PermissionGuideView
    }

    /// The app is in the list once another app has taken it over the window of
    /// System Settings. After any other drag the window says what it said.
    private func dropped(at point: NSPoint, operation: NSDragOperation) {
        guard content?.step != .granted,
              !operation.isEmpty,
              settingsFrame()?.contains(point) == true
        else { return }
        say(.turnOn)
    }

    /// Changes what the window says, and its height with that.
    private func say(_ step: PermissionGuideView.Step) {
        guard let panel, let content, content.step != step else { return }
        content.step = step
        // A link that goes gives up the focus, and takes it back when it comes
        // back to a window that still has the keyboard.
        if content.link.isHidden {
            if panel.firstResponder === content.link { panel.makeFirstResponder(nil) }
        } else if isKey(panel), panel.firstResponder === panel {
            panel.makeFirstResponder(content.link)
            content.link.showRing()
        }
        fit()
        announce(content.words)
    }

    /// The window keeps its top and takes the height of its words, within the
    /// visible part of its screen.
    private func fit() {
        guard let panel, let content else { return }
        let height = content.frame.height
        let frame = panel.frame
        let visible = visibleFrame(frame) ?? frame
        panel.setFrame(
            GuidePlacement.frame(of: frame, height: height, in: visible),
            display: true
        )
        // The window has moved the view by its new height.
        content.setFrameOrigin(.zero)
    }

    private func finishGranted() {
        accessTimer?.invalidate()
        isOver = true
        guard isPresented else {
            announce(text.granted)
            close()
            onGranted()
            return
        }
        say(.granted)
        let timer = Timer(timeInterval: timing.grantedPause, repeats: false) { [weak self] _ in
            self?.close()
        }
        closeTimer = timer
        scheduleTimer(timer)
        onGranted()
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
    /// beside it once two looks agree, and stays there. Without a window in
    /// time it comes all the same, and goes on looking.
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
        move(beside: settings)
        if settings == nil {
            waitingCorner = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        }
        point(at: settings)
        isPresented = true
        present(panel)
        content?.startPulling()
        // The window shows no title, and the sentence names no permission.
        announce("\(text.title). \(content?.words ?? "")")
    }

    private func move(beside settings: NSRect?) {
        guard let panel, let visible = visibleFrame(settings) else { return }
        panel.setFrameOrigin(GuidePlacement.origin(
            of: panel.frame.size,
            beside: settings,
            in: visible
        ))
    }

    /// Once a window of System Settings that came late stands still, the guide
    /// moves beside it, unless the user has moved the guide meanwhile.
    private func follow(_ settings: NSRect?) {
        if let corner = waitingCorner, let settings, settings == lastLook, let panel {
            waitingCorner = nil
            if NSPoint(x: panel.frame.minX, y: panel.frame.maxY) == corner {
                move(beside: settings)
            }
        }
        lastLook = settings
        point(at: settings)
    }

    /// Turns the arrow and the icon to the side where System Settings is now.
    private func point(at settings: NSRect?) {
        guard let panel else { return }
        content?.arrow = GuidePlacement.arrow(from: panel.frame, to: settings)
    }

    private func every(_ interval: TimeInterval, _ action: @escaping () -> Void) -> Timer {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in action() }
        // Lets macOS wake up for several timers at once.
        timer.tolerance = interval * 0.1
        scheduleTimer(timer)
        return timer
    }
}
