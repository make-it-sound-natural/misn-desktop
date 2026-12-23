import Cocoa

/// What the guide says and offers. It has a fixed width and is as high as its
/// texts need.
final class ScreenRecordingPermissionGuideView: NSView {
    private static let width: CGFloat = 560
    private static let margin: CGFloat = 28
    /// The page begins below the buttons of the window.
    private static let top: CGFloat = 54
    private static let bottom: CGFloat = 26
    private static let blockGap: CGFloat = 22
    private static let buttonGap: CGFloat = 8
    private static let textLeft = margin + DraggableAppIcon.side + 20

    let openSettings: PillButton
    let revealInFinder: PillButton
    let cancel: PillButton
    let checkAgain: PillButton

    private let note: TextBlock
    /// Arabic runs from right to left, and so does the whole guide.
    private let isMirrored: Bool

    /// `scale` is the size of the texts in the app, 1 for the usual one.
    /// `developerHint` is a last line in small letters.
    init(
        text: ScreenRecordingPermissionGuideText,
        appURL: URL,
        scale: CGFloat = 1,
        developerHint: String? = nil
    ) {
        openSettings = PillButton(text.openSettings, kind: .soft, scale: scale)
        revealInFinder = PillButton(text.revealInFinder, kind: .soft, scale: scale)
        cancel = PillButton(text.cancel, kind: .soft, scale: scale)
        checkAgain = PillButton(text.checkAgain, kind: .solid, scale: scale)
        let isMirrored = text.title.startsRightToLeft
        self.isMirrored = isMirrored

        func block(_ words: String, _ style: TextBlock.Style, isTitle: Bool = false) -> TextBlock {
            TextBlock(
                words,
                style: style,
                width: Self.width - Self.margin - Self.textLeft,
                isTitle: isTitle,
                isRightToLeft: isMirrored
            )
        }
        let title = block(text.title, .title(scale), isTitle: true)
        let message = block(text.message, .body(scale))
        note = block(text.stillMissing, .alarm(scale))
        super.init(frame: NSRect(x: 0, y: 0, width: Self.width, height: 0))

        var low = Self.top
        for (block, gap) in [(title, 0), (message, 6), (note, 10)] as [(TextBlock, CGFloat)] {
            low = add(block, left: Self.textLeft, top: low + gap)
        }
        note.isHidden = true
        note.wantsLayer = true
        let outline = DraggableAppIcon.outline
        let icon = DraggableAppIcon(appURL: appURL, hint: text.dragInstruction)
        low = max(low, add(icon, left: Self.margin - outline, top: Self.top - outline) - outline)

        if text.presentation.showsDragInstructions {
            let row = DraggableAppPermissionView(
                appURL: appURL,
                title: appURL.deletingPathExtension().lastPathComponent,
                subtitle: text.dragInstruction,
                scale: scale
            )
            row.setFrameSize(NSSize(
                width: Self.width - 2 * Self.margin,
                height: DraggableAppPermissionView.preferredHeight
            ))
            low = add(row, left: Self.margin, top: low + Self.blockGap)
        }
        if let developerHint {
            low = add(block(developerHint, .small(scale)), left: Self.textLeft, top: low + 10)
        }
        let leading = text.presentation.showsRevealInFinder
            ? [openSettings, revealInFinder]
            : [openSettings]
        low = addButtons(leading: leading, top: low + Self.blockGap)
        setFrameSize(NSSize(width: Self.width, height: (low + Self.bottom).rounded(.up)))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        WindowPalette.matching(effectiveAppearance).raised.setFill()
        dirtyRect.fill()
    }

    // MARK: - Places

    /// Puts a view at a place that counts from the edge where reading begins.
    /// Returns its lower edge.
    @discardableResult
    private func add(_ view: NSView, left: CGFloat, top: CGFloat) -> CGFloat {
        let left = isMirrored ? Self.width - left - view.frame.width : left
        let right = left + view.frame.width
        view.frame = NSRect(
            x: left.rounded(),
            y: top.rounded(),
            width: right.rounded() - left.rounded(),
            height: view.frame.height
        )
        addSubview(view)
        return top + view.frame.height
    }

    /// The buttons go on in another row where one is not enough. Cancel and
    /// Check Again stay together at the end.
    private func addButtons(leading: [PillButton], top: CGFloat) -> CGFloat {
        let room = Self.width - 2 * Self.margin
        let height = checkAgain.pill.height
        var left: CGFloat = 0
        var top = top
        func put(_ button: PillButton, at left: CGFloat) {
            let ring = PillButton.ringRoom
            add(button, left: Self.margin + left - ring, top: top - ring)
        }
        func startRow(ifNoRoomFor width: CGFloat) {
            guard left > 0, left + width > room else { return }
            left = 0
            top += height + Self.buttonGap
        }
        for button in leading {
            let width = button.pill.width
            startRow(ifNoRoomFor: width)
            put(button, at: left)
            left += width + Self.buttonGap
        }
        let checkLeft = room - checkAgain.pill.width
        let cancelLeft = checkLeft - Self.buttonGap - cancel.pill.width
        startRow(ifNoRoomFor: room - cancelLeft)
        put(cancel, at: cancelLeft)
        put(checkAgain, at: checkLeft)

        let order = leading + [cancel, checkAgain]
        for (button, next) in zip(order, order.dropFirst() + [order[0]]) {
            button.nextKeyView = next
        }
        return top + height
    }

    // MARK: - The note

    /// Says that macOS has not given the permission yet. The room for these words
    /// is always there, so nothing moves but they.
    func showStillMissing() {
        let isNew = note.isHidden
        note.isHidden = false
        NSAccessibility.post(
            element: window ?? self,
            notification: .announcementRequested,
            userInfo: [
                .announcement: note.accessibilityValue() ?? "",
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        if isNew {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.duration = 0.16
            fade.timingFunction = CAMediaTimingFunction(name: .default)
            note.layer?.add(fade, forKey: "fade")
        }
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -4, 4, -4, 4, 0]
        shake.duration = 0.3
        note.layer?.add(shake, forKey: "shake")
    }
}

private extension TextBlock.Style {
    static func title(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: min(20 * scale, 25), weight: .semibold),
            lineHeight: 1.3,
            color: \.ink
        )
    }

    static func body(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: 13.5 * scale, weight: .regular),
            lineHeight: 1.45,
            color: \.ink
        )
    }

    static func alarm(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: 13.5 * scale, weight: .medium),
            lineHeight: 1.45,
            color: \.bad
        )
    }

    static func small(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: max(11, 12 * scale), weight: .regular),
            lineHeight: 1.45,
            color: \.dim
        )
    }
}
