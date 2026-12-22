import Cocoa

/// The styles in the bubble: after a paste the user can take another one with
/// ⌥1 to ⌥4 or with a click.
extension ShortcutHandler {

    /// Prepares the bubble for the paste that follows.
    func offerStyles(of content: String, pasted: String) {
        guard let current = StyleTone(rawValue: pasted) else { return }
        var texts: [StyleTone: String] = [:]
        for tone in StyleTone.allCases {
            texts[tone] = llmService.pasteableVariant(from: content, variant: tone.rawValue)
        }
        DispatchQueue.main.async {
            self.styleSwapper.start(texts, current: current)
        }
        statusBubble.offer(.styles(StyleOffer(
            current: current,
            names: bubbleTexts.styles,
            onPick: { [weak self] in self?.styleSwapper.take($0) },
            onVisible: { [weak self] isVisible in
                if isVisible {
                    self?.shortcutManager?.enableStyleKeys()
                } else {
                    self?.shortcutManager?.disableStyleKeys()
                }
            }
        )))
    }

    var bubbleTexts: BubbleTexts { methodChannelHandler?.bubbleTexts ?? BubbleTexts() }

    /// The text of another style stands in the other app, or that app does not
    /// let anybody change it. Then the text waits on the clipboard.
    func styleTaken(_ tone: StyleTone, _ isReplaced: Bool) {
        if isReplaced {
            statusBubble.select(tone)
        } else {
            if let text = styleSwapper.text(of: tone) { ClipboardService.setContent(text) }
            statusBubble.offer(.text(bubbleTexts.copied, duration: 3.2))
            statusBubble.updateState(.success)
        }
        methodChannelHandler?.sendStyleTaken(tone.rawValue, isReplaced: isReplaced)
    }
}
