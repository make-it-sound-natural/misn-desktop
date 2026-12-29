import Cocoa

/// The two steps with the app to pull into the list, what to do about an old
/// entry, and the ways to look again or to close. It is narrow enough to stand
/// beside System Settings and as high as its texts need.
final class PermissionGuideView: NSView {
    private static let width: CGFloat = 320
    private static let margin: CGFloat = 20
    /// The page begins below the buttons of the window.
    private static let top: CGFloat = 54
    private static let bottom: CGFloat = 20
    /// Between the number of a step and its words.
    private static let numberGap: CGFloat = 8
    private static let buttonGap: CGFloat = 8
    private static var textWidth: CGFloat { width - 2 * margin }

    let tile: DraggableAppTile
    let closeButton: PillButton
    let checkAgain: PillButton

    private let note: TextBlock
    private let rule = NSView()
    /// Arabic runs from right to left, and so does the whole guide.
    private let isMirrored: Bool

    /// `scale` is the size of the texts in the app, 1 for the usual one.
    init(text: PermissionGuideText, appURL: URL, scale: CGFloat = 1) {
        isMirrored = text.drag.startsRightToLeft
        tile = DraggableAppTile(
            appURL: appURL,
            hint: text.drag,
            width: Self.textWidth,
            scale: scale,
            isMirrored: isMirrored
        )
        closeButton = PillButton(text.close, kind: .soft, scale: scale)
        checkAgain = PillButton(text.checkAgain, kind: .solid, scale: scale)
        note = TextBlock(
            text.stillMissing,
            style: .alarm(scale),
            width: Self.textWidth,
            isRightToLeft: text.drag.startsRightToLeft
        )
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 0))

        var low = addTexts(of: text, scale: scale)
        note.setFrameOrigin(NSPoint(x: Self.margin, y: (low + 8).rounded()))
        addSubview(note)
        note.isHidden = true
        note.wantsLayer = true
        low = addButtons(top: note.frame.maxY + 12)
        setFrameSize(NSSize(width: Self.width, height: (low + Self.bottom).rounded(.up)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        palette.raised.setFill()
        dirtyRect.fill()
        palette.line.setFill()
        rule.frame.fill()
    }

    /// Says that macOS has not given the permission yet. The room for these words
    /// is always there, so nothing moves but they.
    func showStillMissing() {
        note.showAsAlarm()
    }

    // MARK: - Places

    /// Puts everything above the note and returns its lower edge.
    private func addTexts(of text: PermissionGuideText, scale: CGFloat) -> CGFloat {
        var low = Self.top
        low = addBlock(text.title, .heading(scale), top: low, isTitle: true)
        low = addStep(1, text.drag, top: low + 12, scale: scale)
        low = add(tile, leading: Self.margin, top: low + 10)
        low = addStep(2, text.turnOn, top: low + 14, scale: scale)
        if let reopen = text.reopen {
            let indent = StepNumberView.side(scale) + Self.numberGap
            low = addBlock(reopen, .small(scale), top: low + 2, indent: indent)
        }
        // A hairline sets the old entry apart from the steps.
        rule.frame = NSRect(
            x: Self.margin,
            y: (low + 14).rounded(),
            width: Self.textWidth,
            height: 1
        )
        low = addBlock(text.oldEntryTitle, .smallTitle(scale), top: rule.frame.maxY + 12)
        return addBlock(text.oldEntry, .small(scale), top: low)
    }

    private func addBlock(
        _ words: String,
        _ style: TextBlock.Style,
        top: CGFloat,
        indent: CGFloat = 0,
        isTitle: Bool = false
    ) -> CGFloat {
        let block = TextBlock(
            words,
            style: style,
            width: Self.textWidth - indent,
            isTitle: isTitle,
            isRightToLeft: isMirrored
        )
        return add(block, leading: Self.margin + indent, top: top)
    }

    private func addStep(_ number: Int, _ words: String, top: CGFloat, scale: CGFloat) -> CGFloat {
        let sign = StepNumberView(number, scale: scale)
        let signLow = add(sign, leading: Self.margin, top: top)
        let indent = sign.frame.width + Self.numberGap
        return max(signLow, addBlock(words, .step(scale), top: top, indent: indent))
    }

    /// Puts a view at a place that counts from the edge where reading begins.
    /// Returns its lower edge.
    private func add(_ view: NSView, leading: CGFloat, top: CGFloat) -> CGFloat {
        let left = isMirrored ? Self.width - leading - view.frame.width : leading
        // Up, so that a view never covers the foot of the one above.
        view.setFrameOrigin(NSPoint(x: left.rounded(), y: top.rounded(.up)))
        addSubview(view)
        return view.frame.maxY
    }

    /// Close and Check Again stand where reading ends. Where one row is too
    /// narrow for both, Check Again stands above Close.
    private func addButtons(top: CGFloat) -> CGFloat {
        let ring = PillButton.ringRoom
        let height = PillButton.height
        let row = closeButton.pill.width + Self.buttonGap + checkAgain.pill.width
        let isStacked = row > Self.textWidth
        /// `end` is the room between the button and the edge where reading ends.
        func put(_ button: PillButton, end: CGFloat, top: CGFloat) {
            let leading = Self.width - Self.margin - end - button.pill.width
            _ = add(button, leading: leading - ring, top: top - ring)
        }
        put(checkAgain, end: 0, top: top)
        if isStacked {
            put(closeButton, end: 0, top: top + height + Self.buttonGap)
        } else {
            put(closeButton, end: checkAgain.pill.width + Self.buttonGap, top: top)
        }
        closeButton.nextKeyView = checkAgain
        checkAgain.nextKeyView = closeButton
        return top + height + (isStacked ? height + Self.buttonGap : 0)
    }
}

/// The number of a step, in a circle.
final class StepNumberView: NSView {
    static func side(_ scale: CGFloat) -> CGFloat { (20 * scale).rounded() }

    private let label: CTLine
    private let font: NSFont

    init(_ number: Int, scale: CGFloat) {
        font = AppFont.of(size: 12 * scale, weight: .medium)
        label = CTLine.of(String(number), font: font)
        let side = Self.side(scale)
        super.init(frame: NSRect(x: 0, y: 0, width: side, height: side))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let palette = WindowPalette.matching(effectiveAppearance)
        palette.soft.ground.setFill()
        NSBezierPath(ovalIn: bounds).fill()
        let baseline = (bounds.midY + (font.ascender + font.descender) / 2).rounded(.down)
        label.draw(
            at: NSPoint(x: bounds.midX - label.width / 2, y: baseline),
            in: palette.ink
        )
    }
}
