import Carbon
import Cocoa

/// Manages global hotkey registration and validation
class ShortcutManager {
    private var eventHandler: EventHandlerRef?
    private var hotKeyRef: EventHotKeyRef?
    private var hotKeyRefContextReplace: EventHotKeyRef?
    private var hotKeyRefContextAppend: EventHotKeyRef?

    /// ⌥1 to ⌥4 while the bubble shows the styles.
    var styleKeyRefs: [EventHotKeyRef] = []

    private var currentCorrectionShortcut: String?
    private var currentReplaceShortcut: String?
    private var currentAppendShortcut: String?

    private weak var delegate: ShortcutManagerDelegate?
    private var layoutObserver: KeyboardLayoutObserver?

    private let appLog = AppLog(category: "ShortcutManager")

    init(delegate: ShortcutManagerDelegate) {
        self.delegate = delegate
        layoutObserver = KeyboardLayoutObserver { [weak self] in
            self?.followTheLetters()
        }
    }

    func registerShortcut() {
        updateCorrectionShortcut(AppDefaults.correctionShortcut)
        updateReplaceShortcut(AppDefaults.replaceShortcut)
        updateAppendShortcut(AppDefaults.appendShortcut)
    }

    func updateCorrectionShortcut(_ shortcut: String) {
        appLog.log("Updating correction shortcut to: \(shortcut)")
        currentCorrectionShortcut = shortcut

        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }

        registerHotKey(shortcut, id: 1, ref: &hotKeyRef)
    }

    func updateReplaceShortcut(_ shortcut: String) {
        appLog.log("Updating replace shortcut to: \(shortcut)")
        currentReplaceShortcut = shortcut

        if let ref = hotKeyRefContextReplace {
            UnregisterEventHotKey(ref)
            hotKeyRefContextReplace = nil
        }

        registerHotKey(shortcut, id: 2, ref: &hotKeyRefContextReplace)
    }

    func updateAppendShortcut(_ shortcut: String) {
        appLog.log("Updating append shortcut to: \(shortcut)")
        currentAppendShortcut = shortcut

        if let ref = hotKeyRefContextAppend {
            UnregisterEventHotKey(ref)
            hotKeyRefContextAppend = nil
        }

        registerHotKey(shortcut, id: 3, ref: &hotKeyRefContextAppend)
    }

    func disableShortcuts() {
        appLog.log("Disabling global shortcuts")

        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }

        if let ref = hotKeyRefContextReplace {
            UnregisterEventHotKey(ref)
            hotKeyRefContextReplace = nil
        }

        if let ref = hotKeyRefContextAppend {
            UnregisterEventHotKey(ref)
            hotKeyRefContextAppend = nil
        }
    }

    func enableShortcuts() {
        appLog.log("Enabling global shortcuts")

        if let current = currentCorrectionShortcut {
            updateCorrectionShortcut(current)
        } else {
            updateCorrectionShortcut(AppDefaults.correctionShortcut)
        }

        if let current = currentReplaceShortcut {
            updateReplaceShortcut(current)
        } else {
            updateReplaceShortcut(AppDefaults.replaceShortcut)
        }

        if let current = currentAppendShortcut {
            updateAppendShortcut(current)
        } else {
            updateAppendShortcut(AppDefaults.appendShortcut)
        }
    }

    /// A shortcut belongs to its letter. All of them let go first, because one
    /// can need the place that another one has had.
    private func followTheLetters() {
        guard hotKeyRef != nil || hotKeyRefContextReplace != nil || hotKeyRefContextAppend != nil
        else { return }
        disableShortcuts()
        enableShortcuts()
    }

    /// Tells whether a shortcut can be used, and what has its keys when it is
    /// taken.
    func validateShortcut(
        _ shortcut: String,
        completion: @escaping (Bool, ShortcutOwner?) -> Void
    ) {
        guard let (keyCode, modifiers) = parseShortcut(shortcut) else {
            completion(false, nil)
            return
        }

        if let owner = configuredOwner(keyCode, modifiers) {
            completion(false, owner)
            return
        }

        if let owner = systemOwner(keyCode, modifiers) {
            completion(false, owner)
            return
        }

        completion(true, nil)
    }

    // MARK: - Private Methods

    func registerHotKey(_ shortcut: String, id: UInt32, ref: inout EventHotKeyRef?) {
        guard let (keyCode, modifiers) = parseShortcut(shortcut) else {
            appLog.log("Failed to parse shortcut: \(shortcut)")
            return
        }

        let hotKeyID = EventHotKeyID(signature: 0x4D49534E, id: id)
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        if eventHandler == nil {
            let selfPointer = UnsafeMutableRawPointer(
                Unmanaged.passUnretained(self).toOpaque()
            )
            let handlerBlock: EventHandlerUPP = { _, theEvent, userData -> OSStatus in
                guard let userData = userData else { return noErr }
                let manager = Unmanaged<ShortcutManager>
                    .fromOpaque(userData)
                    .takeUnretainedValue()
                return manager.handleHotKey(theEvent)
            }
            InstallEventHandler(
                GetApplicationEventTarget(),
                handlerBlock,
                1,
                &eventType,
                selfPointer,
                &eventHandler
            )
        }

        let status = RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &ref
        )

        if status == noErr {
            appLog.log("Registered shortcut ID \(id): \(shortcut)")
        } else {
            appLog.log(
                "Failed to register shortcut ID \(id): \(shortcut) " +
                "(Status: \(status))"
            )
        }
    }

    private func handleHotKey(_ event: EventRef?) -> OSStatus {
        appLog.log("Shortcut triggered!")

        var hotKeyID = EventHotKeyID()
        GetEventParameter(
            event,
            EventParamName(kEventParamDirectObject),
            EventParamType(typeEventHotKeyID),
            nil,
            MemoryLayout<EventHotKeyID>.size,
            nil,
            &hotKeyID
        )

        delegate?.shortcutManager(self, didTriggerHotKeyWithID: hotKeyID.id)
        return noErr
    }

    private func parseShortcut(_ shortcut: String) -> (UInt32, UInt32)? {
        appLog.log("parseShortcut called with: \(shortcut)")
        let parts = shortcut.lowercased().components(separatedBy: "+")
        var modifiers: UInt32 = 0
        var keyCode: UInt32?

        for part in parts {
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            appLog.log("Parsing part: '\(trimmed)'")
            switch trimmed {
            case "cmd", "command", "meta": modifiers |= UInt32(cmdKey)
            case "shift": modifiers |= UInt32(shiftKey)
            case "ctrl", "control": modifiers |= UInt32(controlKey)
            case "alt", "option": modifiers |= UInt32(optionKey)
            default:
                keyCode = KeyCodeMapper.keyCode(for: trimmed)
                appLog.log(
                    "Parsed key '\(trimmed)' -> code: " +
                    String(describing: keyCode)
                )
            }
        }

        guard let code = keyCode else {
            appLog.log("parseShortcut failed: No key code found")
            return nil
        }
        appLog.log(
            "parseShortcut success: code=\(code), modifiers=\(modifiers)"
        )
        return (code, modifiers)
    }

    private func configuredOwner(
        _ keyCode: UInt32,
        _ modifiers: UInt32
    ) -> ShortcutOwner? {
        if let correction = currentCorrectionShortcut,
           let (corrCode, corrMods) = parseShortcut(correction),
           corrCode == keyCode, corrMods == modifiers {
            return .correction
        }

        if let replace = currentReplaceShortcut,
           let (repCode, repMods) = parseShortcut(replace),
           repCode == keyCode, repMods == modifiers {
            return .replaceContext
        }

        if let append = currentAppendShortcut,
           let (appCode, appMods) = parseShortcut(append),
           appCode == keyCode, appMods == modifiers {
            return .appendContext
        }

        return nil
    }

    private func systemOwner(_ keyCode: UInt32, _ modifiers: UInt32) -> ShortcutOwner? {
        if modifiers == cmdKey {
            return ownerWithCmd(keyCode)
        }

        if modifiers == (cmdKey | shiftKey) {
            return ownerWithCmdShift(keyCode)
        }

        return nil
    }

    private func ownerWithCmd(_ keyCode: UInt32) -> ShortcutOwner? {
        let owners: [String: ShortcutOwner] = [
            "c": .copy,
            "v": .paste,
            "x": .cut,
            "z": .undo,
            "a": .selectAll,
            "q": .quit,
            "w": .closeWindow,
            "space": .spotlight,
            "tab": .appSwitcher
        ]
        return owners.first { KeyCodeMapper.keyCode(for: $0.key) == keyCode }?.value
    }

    private func ownerWithCmdShift(_ keyCode: UInt32) -> ShortcutOwner? {
        if keyCode == kVK_ANSI_3 || keyCode == kVK_ANSI_4 || keyCode == kVK_ANSI_5 {
            return .screenshots
        }
        return nil
    }
}

/// What already uses the keys of a shortcut. Flutter knows these names, see
/// `shortcut_owner.dart`.
enum ShortcutOwner: String, CaseIterable {
    case correction, replaceContext, appendContext
    case copy, paste, cut, undo, selectAll, quit, closeWindow
    case spotlight, appSwitcher, screenshots
}

protocol ShortcutManagerDelegate: AnyObject {
    func shortcutManager(_ manager: ShortcutManager, didTriggerHotKeyWithID id: UInt32)
}
