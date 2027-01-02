import Cocoa

/// The styles in the bubble: after a paste the user can take another one with
/// ⌥1 to ⌥4 or with a click.
extension ShortcutHandler {

    /// Prepares the exchange of the text that is about to be pasted, and says
    /// what the bubble shows after the paste.
    func offerStyles(of content: String, pasted: String) -> BubbleWords {
        guard let current = StyleTone(rawValue: pasted) else { return .nothing }
        let found = StyleTone.allCases.compactMap { tone in
            llmService.pasteableVariant(from: content, variant: tone.rawValue).map { (tone, $0) }
        }
        let texts = Dictionary(uniqueKeysWithValues: found)
        let run = runIdentifier
        DispatchQueue.main.async {
            guard self.runIdentifier == run else { return }
            self.styleSwapper.start(texts, current: current)
        }
        return .styles(StyleOffer(
            current: current,
            names: bubbleTexts.styles.filter { texts[$0.key] != nil },
            onPick: { [weak self] in self?.styleSwapper.take($0) },
            onVisible: { [weak self] isVisible in
                if isVisible {
                    self?.shortcutManager?.enableStyleKeys(for: Array(texts.keys))
                } else {
                    self?.shortcutManager?.disableStyleKeys()
                }
            }
        ))
    }

    var bubbleTexts: BubbleTexts { methodChannelHandler?.bubbleTexts ?? BubbleTexts() }

    /// The text of another style stands in the other app, or that app does not
    /// let anybody change it. Then the text waits on the clipboard.
    func styleTaken(_ tone: StyleTone, _ isReplaced: Bool) {
        if isReplaced {
            statusBubble.select(tone)
        } else {
            if let text = styleSwapper.text(of: tone) { ClipboardService.setContent(text) }
            statusBubble.updateState(.success(.text(bubbleTexts.copied, duration: 3.2)))
        }
        methodChannelHandler?.sendStyleTaken(tone.rawValue, isReplaced: isReplaced)
    }
}
