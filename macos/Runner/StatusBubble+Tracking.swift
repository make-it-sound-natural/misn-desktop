import Cocoa

/// Mouse tracking, cursor tracking, and positioning for StatusBubble
extension StatusBubble {

    /// Updates bubble position to follow the cursor
    /// - Parameter position: The cursor position in screen coordinates
    func updatePosition(to position: NSPoint) {
        let screen = NSScreen.screens.first { NSMouseInRect(position, $0.frame, false) }
        let area = (screen ?? NSScreen.main)?.visibleFrame ?? .infinite
        let disc = Self.discFrame(near: position, offset: cursorOffset, in: area)
        setFrameOrigin(NSPoint(
            x: disc.minX - BubbleView.reach,
            y: disc.minY - BubbleView.margin
        ))
    }

    /// Where the disc stands: below the pointer on the right, or on the other
    /// side of it where there is no room. It never lies under the pointer.
    static func discFrame(
        near point: NSPoint,
        offset: CGFloat,
        in area: NSRect
    ) -> NSRect {
        let side = BubbleView.disc
        var origin = NSPoint(x: point.x + offset, y: point.y - offset - side)
        if origin.x + side > area.maxX { origin.x = point.x - offset - side }
        if origin.y < area.minY { origin.y = point.y + offset }
        origin.x = min(max(origin.x, area.minX), area.maxX - side)
        origin.y = min(max(origin.y, area.minY), area.maxY - side)
        return NSRect(origin: origin, size: NSSize(width: side, height: side))
    }

    /// Whether the pill can open to this side.
    /// - Parameter width: The width of the words beside the disc.
    func hasRoom(for width: CGFloat, onTheLeft isLeft: Bool) -> Bool {
        let left = frame.minX + BubbleView.reach
        let middle = NSPoint(x: frame.midX, y: frame.midY)
        let screen = NSScreen.screens.first { NSMouseInRect(middle, $0.frame, false) }
        guard let area = (screen ?? NSScreen.main)?.visibleFrame else { return true }
        return isLeft
            ? left - width - cursorOffset >= area.minX
            : left + BubbleView.disc + width + cursorOffset <= area.maxX
    }

    /// Starts tracking mouse movement to follow cursor
    func startMouseTracking() {
        stopMouseTracking()

        mouseTrackingMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: .mouseMoved
        ) { [weak self] _ in
            guard let self = self, self.currentState == .processing else { return }

            DispatchQueue.main.async {
                let mouseLocation = NSEvent.mouseLocation
                self.updatePosition(to: mouseLocation)
            }
        }
    }

    /// Stops tracking mouse movement
    func stopMouseTracking() {
        if let monitor = mouseTrackingMonitor {
            NSEvent.removeMonitor(monitor)
            mouseTrackingMonitor = nil
        }
    }
}
