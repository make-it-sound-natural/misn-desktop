import Cocoa

/// State display and visual updates for StatusBubble
extension StatusBubble {

    /// Shows the running mark.
    func showProcessing() {
        draw(.running, result: palette.ink)
    }

    /// Shows the check mark and, after a moment, the words beside it. Over our
    /// own window it stays a check mark, the window has the same words.
    func showSuccess() {
        endOffer()
        let unfolds = !isOwnWindowInFront()
        switch words {
        case .styles(let offer):
            draw(.success, result: palette.hue(offer.current).line)
            if unfolds { unfoldStyles(offer) }
        case .text(let text, _):
            draw(.success, result: palette.ink)
            guard unfolds else { return }
            unfold { BubbleLabelView(text, palette: $0, scale: textScale, isMirrored: $1) }
        case .nothing:
            draw(.success, result: palette.ink)
        }
    }

    /// Shows the flat line of a stopped run.
    func showCancelled() {
        draw(.cancelled, result: palette.stopped)
    }

    /// Shows the error state with a compact “!” indicator (no provider text).
    /// - Parameter message: Retained for logging; not shown in the bubble.
    func showError(message: String) {
        appLog.log("showError(), message length: \(message.count)")
        appLog.debugOnly("showError() with message: \(message)")
        draw(.error, result: palette.failed)
        present()
    }

    func draw(_ pose: MarkPose, result: NSColor) {
        let colors = MarkView.Colors(ring: palette.ring, wave: palette.ink, result: result)
        bubbleView.show(pose, colors: colors, animated: !isCalm)
    }

    /// Opens the pill on the side where it has room. An open pill gets the new
    /// words on the same side as long as they fit there.
    /// - Parameter make: Gets the colours and whether it opens to the left.
    @discardableResult
    func unfold<Words: NSView>(_ make: (BubblePalette, Bool) -> Words) -> Words {
        var toLeft = opensLeft ?? false
        var view = make(palette, toLeft)
        if !hasRoom(for: view.frame.width, onTheLeft: toLeft) {
            toLeft.toggle()
            view = make(palette, toLeft)
        }
        opensLeft = toLeft
        bubbleView.unfold(view, toLeft: toLeft, animated: !isCalm)
        return view
    }

    /// How long the bubble stays in its present state.
    private var duration: TimeInterval {
        currentState == .success ? words.duration : BubbleWords.nothing.duration
    }

    /// Schedules automatic dismissal (success, cancelled, error).
    /// Uses `.common` run-loop mode so the timer still fires during event tracking.
    func scheduleDismiss() {
        dismissTimer?.invalidate()
        let timer = Timer(timeInterval: duration, repeats: false) { [weak self] _ in
            self?.hide()
        }
        RunLoop.main.add(timer, forMode: .common)
        dismissTimer = timer
    }
}
