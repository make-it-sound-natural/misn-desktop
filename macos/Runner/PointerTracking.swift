import Cocoa

extension NSView {
    /// Hears when the pointer enters and leaves a part of the view, also while
    /// another app is in front. To be called from `updateTrackingAreas`.
    func trackPointer(in rect: NSRect) {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: rect,
            options: [.mouseEnteredAndExited, .activeAlways],
            owner: self
        ))
    }
}

/// A view that tells when the pointer leaves it, also while another app is in
/// front.
final class HoverView: NSView {
    var onLeave: () -> Void = {}

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackPointer(in: bounds)
    }

    override func mouseExited(with event: NSEvent) { onLeave() }
}
