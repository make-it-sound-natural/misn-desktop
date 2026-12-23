import Cocoa

/// What the focused field of an app tells about our paste.
enum PasteState {
    /// Our text still stands right before the caret.
    case intact
    /// Something else stands there now.
    case changed
    /// The app does not tell what stands there. Some do that only in front.
    case unknown
}

/// Verifies that a paste this app performed is still intact.
extension AccessibilityHelper {
    private static let pasteVerificationLog = AppLog(
        category: "PasteVerification"
    )

    /// Returns whether [text] sits immediately before the caret in the app's
    /// focused text element.
    ///
    /// Used to confirm that a paste this app performed is still the last
    /// thing in that field before undoing it. If anything has been typed,
    /// deleted, or the focus moved, this returns false and the caller must
    /// not send an undo.
    static func focusedTextEndsWith(
        _ text: String,
        for app: NSRunningApplication
    ) -> Bool {
        pasteState(
            of: text,
            in: app.processIdentifier,
            reader: LiveAXElementReader()
        ) == .intact
    }

    /// Looks at our paste while the app is still behind our window. An app that
    /// hangs must not hold up a click of the user for the ~6 s that macOS
    /// allows for every answer.
    static func pasteState(
        of text: String,
        inAppBehind app: NSRunningApplication
    ) -> PasteState {
        pasteState(
            of: text,
            in: app.processIdentifier,
            reader: LiveAXElementReader(),
            timeout: 0.5
        )
    }

    /// Asks the app for its focused field and compares what stands before the
    /// caret with [text]. Blocks until the app has answered.
    /// - Parameter timeout: how many seconds the app has for every answer. Nil
    ///   leaves that to macOS.
    static func pasteState<Reader: AXElementReading>(
        of text: String,
        in processID: pid_t,
        reader: Reader,
        timeout: Float? = nil
    ) -> PasteState {
        func unknown(_ reason: String) -> PasteState {
            pasteVerificationLog.log("Cannot verify paste: \(reason)")
            return .unknown
        }

        let app = reader.applicationElement(processID: processID)
        if let timeout { reader.setMessagingTimeout(timeout, for: app) }
        let focused = reader.element(kAXFocusedUIElementAttribute, of: app)
        guard let field = try? focused.get() else {
            return unknown("no focused element")
        }
        if let timeout { reader.setMessagingTimeout(timeout, for: field) }
        guard let value = try? reader.string(kAXValueAttribute, of: field).get()
        else {
            return unknown("focused element has no readable value")
        }
        let selection = reader.range(kAXSelectedTextRangeAttribute, of: field)
        guard let range = try? selection.get() else {
            return unknown("no selection range")
        }

        let caret = range.location + range.length
        guard caret >= 0, caret <= (value as NSString).length else {
            return unknown("the caret is outside of the text")
        }
        guard suffixMatches(text, in: value, atCaret: caret) else {
            pasteVerificationLog.log("Cannot verify paste: our text is not at the caret")
            return .changed
        }
        return .intact
    }

    /// Returns whether [pasted] occupies the positions ending at [caret]
    /// in [value].
    ///
    /// Split out from the AX plumbing so the arithmetic can be tested without
    /// a live application.
    ///
    /// [caret] is an offset in UTF-16 code units, because that is what
    /// `kAXSelectedTextRangeAttribute` reports — it is an `NSRange`. The
    /// comparison therefore has to happen in the same unit: indexing a
    /// `Character` array with this offset misaligns as soon as the text holds
    /// an emoji, a non-BMP character, or a decomposed diacritic, which
    /// silently disabled the whole replacement for that field.
    static func suffixMatches(
        _ pasted: String,
        in value: String,
        atCaret caret: Int
    ) -> Bool {
        guard !pasted.isEmpty else { return false }

        // NSString indexes in UTF-16 too, and slicing it copies only the
        // suffix — the focused element may hold an entire document, so this
        // must not walk or materialise the whole value.
        let haystack = value as NSString
        let length = (pasted as NSString).length
        guard caret >= length, caret <= haystack.length else { return false }

        let range = NSRange(location: caret - length, length: length)
        return haystack.substring(with: range) == pasted
    }
}
