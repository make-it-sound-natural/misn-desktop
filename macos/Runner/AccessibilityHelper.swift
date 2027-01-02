import Cocoa

/// Helper for checking macOS accessibility permissions and element editability
struct AccessibilityHelper {
    struct EditabilityResult {
        let isEditable: Bool
        let reason: String?
    }

    private static let appLog = AppLog(category: "AccessibilityHelper")

    /// Known code editors that don't properly expose accessibility for text views
    /// These apps have custom text rendering and AX APIs return AXWindow instead of AXTextArea
    static let knownCodeEditors: Set<String> = [
        "com.sublimetext.4",
        "com.sublimetext.3",
        "com.sublimetext.2",
        "com.sublimehq.Sublime-Text",
        "com.microsoft.VSCode",
        "com.visualstudio.code.oss",
        "com.jetbrains.intellij",
        "com.jetbrains.intellij.ce",
        "com.jetbrains.WebStorm",
        "com.jetbrains.pycharm",
        "com.jetbrains.CLion",
        "com.jetbrains.goland",
        "com.jetbrains.rider",
        "com.jetbrains.AppCode",
        "com.jetbrains.PhpStorm",
        "com.jetbrains.RubyMine",
        "com.jetbrains.DataGrip",
        "com.github.atom",
        "io.brackets.appshell",
        "com.panic.Nova",
        "com.barebones.bbedit",
        "com.macromates.TextMate",
        "com.coteditor.CotEditor",
        "abnerworks.Typora",
        "com.toketaware.Emacs",
        "org.vim.MacVim",
        "net.kovidgoyal.kitty",
        "com.googlecode.iterm2",
        "com.apple.Terminal"
    ]

    /// List of roles that are typically editable text fields
    private static let editableRoles: Set<String> = [
        "AXTextField",
        "AXTextArea",
        "AXComboBox",
        "AXSearchField",
        "AXSecureTextField"
    ]

    /// Checks if accessibility permissions are granted. While they are missing,
    /// this also makes macOS show its alert about them.
    /// - Returns: true if the app is trusted with accessibility permissions
    static func checkPermissions() -> Bool {
        AccessibilityPermissionProbe.status(prompt: true)
    }

    /// Checks if the currently focused UI element is editable
    /// - Returns: EditabilityResult with isEditable status and optional reason
    static func checkFocusedElementIsEditable() -> EditabilityResult {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else {
            appLog.log("No frontmost application found")
            return EditabilityResult(isEditable: false, reason: "No active application")
        }

        if let bundleId = frontApp.bundleIdentifier, knownCodeEditors.contains(bundleId) {
            appLog.log(
                "Known code editor detected: \(bundleId) - allowing operation"
            )
            return EditabilityResult(isEditable: true, reason: nil)
        }

        guard let axElement = getFocusedElement(for: frontApp) else {
            return EditabilityResult(isEditable: true, reason: nil)
        }

        let role = getElementRole(axElement)
        appLog.log("Focused element role: \(role)")

        return checkElementEditability(axElement, role: role, appName: frontApp.localizedName)
    }

    /// Returns the focused window's Core Graphics window id when macOS exposes it.
    static func focusedWindowID(for app: NSRunningApplication) -> CGWindowID? {
        focusedWindow(for: app)?.number
    }

    /// Some apps expose only the AX window. It can still be compared with CFEqual.
    ///
    /// - Parameter timeout: How many seconds the app has for each answer. By
    ///   default the time that macOS gives.
    static func focusedWindow(
        for app: NSRunningApplication, timeout: Float? = nil
    ) -> (element: AXUIElement, number: CGWindowID?)? {
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        if let timeout { AXUIElementSetMessagingTimeout(appElement, timeout) }

        var focusedWindow: CFTypeRef?
        let focusResult = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedWindowAttribute as CFString,
            &focusedWindow
        )

        guard focusResult == .success, let focusedWindow = focusedWindow else {
            appLog.log(
                "Could not get focused window (error: \(focusResult.rawValue))"
            )
            return nil
        }

        guard CFGetTypeID(focusedWindow) == AXUIElementGetTypeID() else { return nil }
        let windowElement = unsafeBitCast(focusedWindow, to: AXUIElement.self)
        if let timeout { AXUIElementSetMessagingTimeout(windowElement, timeout) }
        var windowNumber: CFTypeRef?
        let numberResult = AXUIElementCopyAttributeValue(
            windowElement,
            "AXWindowNumber" as CFString,
            &windowNumber
        )

        guard numberResult == .success,
              let number = windowNumber as? NSNumber else {
            appLog.log(
                "Could not get focused window id " +
                "(error: \(numberResult.rawValue))"
            )
            return (windowElement, nil)
        }

        return (windowElement, CGWindowID(number.uint32Value))
    }

    private static func getFocusedElement(for app: NSRunningApplication) -> AXUIElement? {
        let pid = app.processIdentifier
        let appElement = AXUIElementCreateApplication(pid)

        var focusedElement: CFTypeRef?
        let focusResult = AXUIElementCopyAttributeValue(
            appElement,
            kAXFocusedUIElementAttribute as CFString,
            &focusedElement
        )

        if focusResult != .success {
            appLog.log(
                "Could not get focused element (error: \(focusResult.rawValue))"
            )
            return nil
        }

        guard let element = focusedElement else {
            appLog.log("Focused element is nil")
            return nil
        }

        return unsafeBitCast(element, to: AXUIElement.self)
    }

    private static func getElementRole(_ element: AXUIElement) -> String {
        var roleValue: CFTypeRef?
        let roleResult = AXUIElementCopyAttributeValue(
            element,
            kAXRoleAttribute as CFString,
            &roleValue
        )

        if roleResult == .success, let roleStr = roleValue as? String {
            return roleStr
        }

        return "unknown"
    }

    private static func checkElementEditability(
        _ element: AXUIElement,
        role: String,
        appName: String?
    ) -> EditabilityResult {
        if editableRoles.contains(role) {
            appLog.log("Element is editable (role: \(role))")
            return EditabilityResult(isEditable: true, reason: nil)
        }

        if checkAXEditableAttribute(element) {
            return EditabilityResult(isEditable: true, reason: nil)
        }

        if role == "AXWebArea" || role == "AXGroup" || role == "AXScrollArea" {
            appLog.log("Web/Group/ScrollArea detected - allowing operation")
            return EditabilityResult(isEditable: true, reason: nil)
        }

        if checkTextSelectionSupport(element) {
            return EditabilityResult(isEditable: true, reason: nil)
        }

        return notEditableResult(role: role, appName: appName)
    }

    private static func checkAXEditableAttribute(_ element: AXUIElement) -> Bool {
        var editableValue: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            element,
            "AXEditable" as CFString,
            &editableValue
        )

        if result == .success, let isEditable = editableValue as? Bool, isEditable {
            appLog.log("Element is editable (AXEditable: true)")
            return true
        }

        return false
    }

    private static func checkTextSelectionSupport(_ element: AXUIElement) -> Bool {
        var selectedTextValue: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            &selectedTextValue
        )

        if result == .success {
            appLog.log("Element supports text selection")
            return true
        }

        return false
    }

    private static func notEditableResult(role: String, appName: String?) -> EditabilityResult {
        let name = appName ?? "Unknown app"
        appLog.log("Element is not editable (role: \(role), app: \(name))")

        let reason = reasonForRole(role)
        return EditabilityResult(isEditable: false, reason: reason)
    }

    private static func reasonForRole(_ role: String) -> String {
        switch role {
        case "AXButton":
            return "You're focused on a button, not a text field"
        case "AXImage":
            return "You're focused on an image, not a text field"
        case "AXLink":
            return "You're focused on a link, not a text field"
        case "AXStaticText":
            return "You're focused on static text that can't be edited"
        case "AXWindow", "AXApplication":
            return "Focus on a text field to use this shortcut"
        default:
            return "The current element is not a text field"
        }
    }
}
