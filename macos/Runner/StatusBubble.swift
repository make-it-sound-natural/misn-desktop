import Cocoa

/// A floating status bubble that appears near the cursor to show processing status.
/// Shows the mark of the app in different states: running, a check mark, a flat
/// line or an exclamation mark. After a rewrite it offers the styles.
class StatusBubble: NSPanel {

    enum State: Equatable {
        case processing
        /// With what stands beside the check mark.
        case success(BubbleWords)
        case cancelled
        /// The bubble shows a sign for all of them. VoiceOver says the reason.
        case error(RewriteFailureReason)

        /// The state for the log, without any words.
        var caseName: String {
            switch self {
            case .processing: return "processing"
            case .success: return "success"
            case .cancelled: return "cancelled"
            case .error(let reason): return "error (\(reason.rawValue))"
            }
        }

        /// How long the bubble stays.
        var duration: TimeInterval {
            if case .success(let words) = self { return words.duration }
            return BubbleWords.nothing.duration
        }
    }

    // MARK: - Singleton

    static let shared = StatusBubble()
    let appLog = AppLog(category: "StatusBubble")

    // MARK: - UI Components

    let bubbleView = BubbleView()

    /// The visible part: the disc, or the pill that has unfolded from it.
    var containerView: NSView { bubbleView.pill }

    // MARK: - Constants

    let cursorOffset: CGFloat = 15

    // MARK: - State

    var dismissTimer: Timer?
    private(set) var currentState: State = .processing
    var mouseTrackingMonitor: Any?

    /// Whether this run only copies the selected text as context.
    var isCopying = false

    var texts = BubbleTexts()

    /// Lets VoiceOver say something.
    lazy var announce: (String) -> Void = { [weak self] in self?.postAnnouncement($0) }

    /// There the user chooses the style in the window itself.
    var isOwnWindowInFront: () -> Bool = { NSApp.isActive && NSApp.mainWindow != nil }

    /// The process of the app in front. Like `workspaceCenter`, a test replaces
    /// it, because on a real Mac another app can come to the front at any time.
    var appInFront: () -> pid_t? = {
        NSWorkspace.shared.frontmostApplication?.processIdentifier
    }

    /// Tells when another app or another space comes to the front.
    var workspaceCenter = NSWorkspace.shared.notificationCenter

    /// The size of the text in the app divided by its default.
    var textScale: CGFloat = 1

    /// The styles on screen. As long as this is set, ⌥1 to ⌥4 take a style.
    var shownOffer: StyleOffer?
    weak var styleKeys: StyleKeysView?
    var offerMonitors: [Any] = []
    var offerObservers: [NSObjectProtocol] = []
    /// Whether the pointer is on the styles.
    var isHeld = false

    /// Puts the panel in front of the windows of all apps.
    lazy var present: () -> Void = { [weak self] in self?.orderFrontRegardless() }

    /// Whether the bubble is on screen and not on its way out.
    private(set) var isShown = false

    var isRunning: Bool { isShown && currentState == .processing }

    /// The side to which the pill has opened. It stays there while the words
    /// change.
    var opensLeft: Bool?

    /// Incremented at the start of every `show` and `hide`. A `hide` animation
    /// completion only calls `orderOut` if this value still matches the session
    /// captured when that `hide` began—so a newer `show` invalidates stale
    /// completions (fixes panel staying hidden after dismiss then new error).
    private var surfaceLifecycleGeneration: UInt64 = 0

    // MARK: - Initialization

    private init() {
        super.init(
            contentRect: NSRect(origin: .zero, size: BubbleView.size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        setupPanel()
        setupUI()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(ownAppCameToFront),
            name: NSApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    // MARK: - Public Methods

    /// Shows the bubble at the specified screen position with the given state.
    /// - Parameters:
    ///   - position: The screen position (typically mouse location)
    ///   - state: The initial state to display
    func show(at position: NSPoint, state: State = .processing) {
        appLog.log("show() called with state: \(state.caseName)")
        dismissTimer?.invalidate()
        dismissTimer = nil
        endOffer()
        isCopying = false

        appear(at: position)
        updateState(state)

        // Start following mouse if processing
        if state == .processing {
            startMouseTracking()
        }
    }

    /// Lets the disc of a new run fade in near the cursor.
    private func appear(at position: NSPoint) {
        surfaceLifecycleGeneration += 1
        isShown = true
        opensLeft = nil
        bubbleView.reset()
        updatePosition(to: position)

        alphaValue = 0
        present()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.15
            self.animator().alphaValue = 1
        }
    }

    /// Updates the bubble state and schedules auto-dismiss for terminal states.
    /// - Parameter state: The new state to display
    func updateState(_ state: State) {
        appLog.log("updateState() to: \(state.caseName)")
        currentState = state

        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // The bubble may have gone while the run went on, because it has
            // shown a copied context meanwhile. The result brings it back.
            if state != .processing, !self.isShown {
                self.appear(at: NSEvent.mouseLocation)
            }
            self.updateBackgroundColor()

            switch state {
            case .processing:
                self.showProcessing()
                self.startMouseTracking()

            case .success(let words):
                self.stopMouseTracking()
                self.showSuccess(words)
                self.scheduleDismiss()

            case .cancelled:
                self.stopMouseTracking()
                self.showCancelled()
                self.scheduleDismiss()

            case .error:
                self.stopMouseTracking()
                self.showError()
                self.scheduleDismiss()
            }
            self.speak(state)
        }
    }

    /// Hides the bubble immediately.
    func hide() {
        appLog.log("hide() called, currentState: \(currentState.caseName)")
        isShown = false
        surfaceLifecycleGeneration += 1
        let hideSessionGeneration = surfaceLifecycleGeneration
        dismissTimer?.invalidate()
        dismissTimer = nil
        stopMouseTracking()
        endOffer()

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.15
            self.animator().alphaValue = 0
        }, completionHandler: {
            guard hideSessionGeneration == self.surfaceLifecycleGeneration else {
                return
            }
            self.orderOut(nil)
            self.bubbleView.reset()
        })
    }
}
