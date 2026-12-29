import Cocoa

/// What VoiceOver hears: the bubble itself shows signs, not words.
extension StatusBubble {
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
        case .success(.styles(let offer)):
            return offer.names[offer.current] ?? texts.done
        case .success(.text(let text, _)):
            return text
        case .success(.nothing):
            return texts.done
        case .cancelled:
            return texts.windowChanged
        case .error(let reason):
            return texts.word(for: reason)
        }
    }

}

/// Lets VoiceOver say `words`. The announcement is posted for the app, as
/// `NSAccessibilityConstants.h` asks.
func announceToVoiceOver(_ words: String) {
    NSAccessibility.post(
        element: NSApp as Any,
        notification: .announcementRequested,
        userInfo: [
            .announcement: words,
            .priority: NSAccessibilityPriorityLevel.high.rawValue
        ]
    )
}
