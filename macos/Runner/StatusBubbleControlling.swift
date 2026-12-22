import Cocoa

/// Test seam for the floating status bubble; production uses `StatusBubble.shared`.
protocol StatusBubbleControlling: AnyObject {
    var isShowingError: Bool { get }
    func show(at position: NSPoint, state: StatusBubble.State)
    func hide()
    func updateState(_ state: StatusBubble.State)
    /// Says what the next success shows beside the check mark.
    func offer(_ words: BubbleWords)
    /// Marks another style in a bubble that offers the styles.
    func select(_ tone: StyleTone)
}

extension StatusBubbleControlling {
    func offer(_ words: BubbleWords) {}
    func select(_ tone: StyleTone) {}
}

extension StatusBubble: StatusBubbleControlling {}
