import Cocoa

/// UI setup and appearance management for StatusBubble
extension StatusBubble {

    /// Configures the panel properties for floating bubble behavior
    func setupPanel() {
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        // The view draws the shadow: it has to follow the pill while it opens.
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        // Otherwise the bubble would bring back the main window after ⌘H.
        canHide = false

        // Clicks go through to the app below. Only while the pointer is on the
        // styles does the bubble take them, see `StatusBubble+Offer`.
        ignoresMouseEvents = true

        // Prevent the panel from becoming key or main window
        becomesKeyOnlyIfNeeded = true
    }

    /// Puts the view into the panel, showing the disc.
    func setupUI() {
        contentView = bubbleView
        bubbleView.reset()
        updateBackgroundColor()
    }

    /// The colours for the theme of the app.
    var palette: BubblePalette { .matching(effectiveAppearance) }

    /// Updates the background color based on the current appearance
    func updateBackgroundColor() {
        bubbleView.setGround(palette)
    }

    /// Whether the user has asked macOS for less movement.
    var isCalm: Bool { ReduceMotionObserver.isReduced }
}
