import Cocoa

/// What VoiceOver hears: the bubble itself shows signs, not words.
extension StatusBubble {
    /// - Parameter reason: Of the next error.
    func explain(_ reason: RewriteFailureReason) {
        DispatchQueue.main.async { self.reason = reason }
    }

    /// Names the bubble after its state and announces the end of a run.
    func speak(_ state: State) {
        let word = word(for: state)
        if state == .processing {
            bubbleView.setAccessibilityLabel(word)
        } else {
            speak(word)
        }
    }

    func speak(_ word: String) {
        bubbleView.setAccessibilityLabel(word)
        announce(word)
    }

    private func word(for state: State) -> String {
        switch state {
        case .processing:
            return isCopying ? texts.copying : texts.rewriting
        case .success:
            switch words {
            case .styles(let offer): return offer.names[offer.current] ?? texts.done
            case .text(let text, _): return text
            case .nothing: return texts.done
            }
        case .cancelled:
            return texts.windowChanged
        case .error:
            return texts.word(for: reason)
        }
    }

    func postAnnouncement(_ words: String) {
        NSAccessibility.post(
            element: self,
            notification: .announcementRequested,
            userInfo: [
                .announcement: words,
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
    }
}
