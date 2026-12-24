import AppKit

/// The small window that helps to give the permission for screen recording. It
/// waits until macOS has given it or the user has had enough.
final class ScreenRecordingPermissionGuideController: NSObject, NSWindowDelegate {
    private let text: ScreenRecordingPermissionGuideText
    private let appURL: URL
    private let hasAccess: () -> Bool
    private let finish: (NSApplication.ModalResponse) -> Void

    /// `finish` ends `presentModal` with an answer.
    init(
        text: ScreenRecordingPermissionGuideText,
        appURL: URL = Bundle.main.bundleURL,
        hasAccess: @escaping () -> Bool = ScreenRecordingPermission.hasAccess,
        finish: @escaping (NSApplication.ModalResponse) -> Void = {
            NSApp.stopModal(withCode: $0)
        }
    ) {
        self.text = text
        self.appURL = appURL
        self.hasAccess = hasAccess
        self.finish = finish
    }

    /// Does something that waits for the user, such as `presentModal`.
    ///
    /// In a block of the main queue that would stop the whole queue until the
    /// guide closes. System Settings would not open beside it.
    static func afterThisEvent(_ action: @escaping () -> Void) {
        RunLoop.main.perform(action)
    }

    func presentModal() -> Bool {
        let panel = makePanel()
        NSApp.activate(ignoringOtherApps: true)
        if text.openSettingsOnAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                self?.openSettings()
            }
        }
        panel.makeKeyAndOrderFront(nil)
        let response = NSApp.runModal(for: panel)
        panel.orderOut(nil)
        return response == .OK
    }

    func makePanel() -> NSPanel {
        let content = makeContentView()
        let panel = GuidePanel(
            contentRect: content.frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        // Nobody sees the title, but VoiceOver says it.
        panel.title = text.title
        panel.isReleasedWhenClosed = false
        // It stays beside System Settings.
        panel.hidesOnDeactivate = false
        panel.delegate = self
        panel.isMovableByWindowBackground = true
        WindowTitleBar.clear(panel)
        panel.setContentSize(content.frame.size)
        panel.contentView = content
        panel.initialFirstResponder = content.checkAgain
        panel.center()
        return panel
    }

    func makeContentViewForTesting() -> NSView {
        makeContentView()
    }

    private func makeContentView() -> ScreenRecordingPermissionGuideView {
        #if DEBUG
        let hint: String? = text.debugHint
        #else
        let hint: String? = nil
        #endif
        let view = ScreenRecordingPermissionGuideView(
            text: text,
            appURL: appURL,
            scale: StatusBubble.shared.textScale,
            developerHint: hint
        )
        view.openSettings.onPress = { [weak self] in self?.openSettings() }
        view.revealInFinder.onPress = { [weak self] in self?.revealInFinder() }
        view.cancel.onPress = { [finish] in finish(.cancel) }
        view.cancel.keyEquivalent = "\u{1b}"
        view.checkAgain.onPress = { [weak self, weak view] in
            guard let self else { return }
            if self.hasAccess() {
                self.finish(.OK)
            } else {
                view?.showStillMissing()
            }
        }
        view.checkAgain.keyEquivalent = "\r"
        return view
    }

    private func openSettings() {
        guard let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        ) else { return }
        NSWorkspace.shared.open(url)
    }

    private func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([appURL])
    }

    /// The window goes when `presentModal` has its answer, and fades out then.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        finish(.cancel)
        return false
    }
}

/// A window that comes and goes like the main one.
private final class GuidePanel: NSPanel {
    private lazy var fader = WindowFader(window: self)

    override var windowTitlebarLayoutDirection: NSUserInterfaceLayoutDirection {
        .leftToRight
    }

    override func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
        fader.order(place) { super.order(place, relativeTo: otherWin) }
    }
}
