import Foundation

/// Exchanges the text that was just pasted for another style of the same
/// rewrite.
///
/// Lives on the main queue. One exchange runs at a time. Of the styles that are
/// chosen meanwhile only the last one counts.
final class StyleSwapper {
    /// Puts a text in the place of the pasted one and says whether it worked.
    typealias Replace = (String, @escaping (Bool) -> Void) -> Void

    private let replace: Replace
    /// Gets the style and whether its text now stands in the other app.
    private let onTaken: (StyleTone, Bool) -> Void
    private var texts: [StyleTone: String] = [:]
    /// The style whose text stands in the other app.
    private(set) var current: StyleTone?
    private var next: StyleTone?
    /// Counts the pastes and the stops, so that the end of an old exchange is
    /// recognised.
    private var paste = 0
    private var isBusy = false

    init(replace: @escaping Replace, onTaken: @escaping (StyleTone, Bool) -> Void) {
        self.replace = replace
        self.onTaken = onTaken
    }

    /// Begins with a new paste. An exchange that still runs belongs to the last
    /// one: its end is ignored.
    func start(_ texts: [StyleTone: String], current: StyleTone) {
        self.texts = texts
        self.current = current
        stop()
    }

    /// Nobody hears any more of an exchange that still runs.
    func stop() {
        next = nil
        paste += 1
        isBusy = false
    }

    func text(of tone: StyleTone) -> String? { texts[tone] }

    func take(_ tone: StyleTone) {
        guard let text = texts[tone] else { return }
        guard !isBusy else {
            next = tone
            return
        }
        guard tone != current else { return }
        isBusy = true
        let paste = paste
        replace(text) { [weak self] isReplaced in
            guard let self, paste == self.paste else { return }
            self.isBusy = false
            let waiting = self.next
            self.next = nil
            if isReplaced { self.current = tone }
            self.onTaken(tone, isReplaced)
            if isReplaced, let waiting { self.take(waiting) }
        }
    }
}
