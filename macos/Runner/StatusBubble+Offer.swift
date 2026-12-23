import Cocoa

/// The four styles in the bubble: taking another one, and when they go.
extension StatusBubble {

    /// - Parameter words: Shown by the next success beside the check mark.
    func offer(_ words: BubbleWords) {
        DispatchQueue.main.async { self.words = words }
    }

    func unfoldStyles(_ offer: StyleOffer) {
        let keys = unfold { palette, isMirrored in
            StyleKeysView(
                current: offer.current,
                names: offer.names,
                palette: palette,
                scale: textScale,
                isMirrored: isMirrored
            )
        }
        keys.onPick = offer.onPick
        styleKeys = keys
        shownOffer = offer
        startWatching()
        offer.onVisible(true)
    }

    /// Marks another style after its text has replaced the last one.
    func select(_ tone: StyleTone) {
        guard shownOffer != nil else { return }
        shownOffer?.current = tone
        styleKeys?.select(tone, animated: !isCalm)
        draw(.success, result: palette.hue(tone).line)
        if let name = texts.styles[tone] { speak(name) }
        if !isHeld { scheduleDismiss() }
    }

    /// Our window shows the same styles, so the bubble would only be in the way.
    /// An error stays: the window comes to the front because of it.
    @objc func ownAppCameToFront() {
        if currentState == .success, dismissTimer != nil { hide() }
    }

    // MARK: - The pointer and the keyboard

    /// The styles go as soon as the user types on or clicks elsewhere, and they
    /// stay while the pointer is on them.
    private func startWatching() {
        let moves = NSEvent.addGlobalMonitorForEvents(matching: .mouseMoved) { [weak self] _ in
            self?.pointerMoved()
        }
        let others: NSEvent.EventTypeMask = [.keyDown, .leftMouseDown, .rightMouseDown]
        let goesOn = NSEvent.addGlobalMonitorForEvents(matching: others) { [weak self] event in
            // Our own ⌘Z and ⌘V arrive here too.
            guard !event.isFromThisApp else { return }
            self?.hide()
        }
        offerMonitors = [moves, goesOn].compactMap { $0 }
        bubbleView.onLeave = { [weak self] in self?.hold(false) }
        watchTheAppInFront()
    }

    /// The text stands in the app that is in front now. In every other one
    /// ⌥1 to ⌥4 are characters again.
    private func watchTheAppInFront() {
        let workspace = NSWorkspace.shared
        let front = workspace.frontmostApplication?.processIdentifier
        let center = workspace.notificationCenter
        let anotherApp = center.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: nil
        ) { [weak self] in
            let app = $0.userInfo?[NSWorkspace.applicationUserInfoKey]
            let number = (app as? NSRunningApplication)?.processIdentifier
            if number != front { self?.hide() }
        }
        let anotherSpace = center.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in self?.hide() }
        offerObservers = [anotherApp, anotherSpace]
    }

    func endOffer() {
        shownOffer?.onVisible(false)
        shownOffer = nil
        offerMonitors.forEach(NSEvent.removeMonitor)
        offerMonitors = []
        offerObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        offerObservers = []
        bubbleView.onLeave = {}
        styleKeys = nil
        isHeld = false
        ignoresMouseEvents = true
    }

    private func pointerMoved() {
        let point = convertPoint(fromScreen: NSEvent.mouseLocation)
        if bubbleView.contains(point) != isHeld { hold(!isHeld) }
    }

    /// While the pointer is on the bubble it takes clicks and does not leave.
    private func hold(_ isOver: Bool) {
        guard isHeld != isOver else { return }
        isHeld = isOver
        ignoresMouseEvents = !isOver
        if isOver {
            dismissTimer?.invalidate()
        } else {
            scheduleDismiss()
        }
    }
}

private extension NSEvent {
    /// Whether this app has made the event, such as a simulated ⌘V.
    var isFromThisApp: Bool {
        let sender = cgEvent?.getIntegerValueField(.eventSourceUnixProcessID)
        return sender == Int64(ProcessInfo.processInfo.processIdentifier)
    }
}
