import AppKit

/// Where a screenshot would be taken, recorded when the shortcut fired.
struct ScreenshotTarget {
    let bundleId: String?
    let windowID: CGWindowID?
    let cursorLocation: NSPoint?
}

/// The screen context a shortcut run sends next to the selected text.
struct CollectedContext {
    let accessibilityContext: AccessibilityContext?
    let accessibilityFallbackReason: AccessibilityContext.UnusableReason?
    let screenshot: ScreenshotCaptureResult
    /// Details for the request record when App context was read.
    let capture: RequestCapture?
}

/// Runs the Accessibility read and the screenshot for a shortcut run and
/// applies `ContextSourcePolicy` to them.
final class ContextSourceCollector {
    private let accessibilityCapturer: AccessibilityContextCapturing
    private let screenshotCapturer: ScreenshotCapturing
    private let captureDeadline: TimeInterval
    /// Serial, so a hung app cannot pile up reads from repeated shortcuts.
    private let accessibilityQueue = DispatchQueue(
        label: "com.makeitsoundnatural.accessibility-context",
        qos: .userInitiated
    )

    private let appLog = AppLog(category: "ContextSource")

    init(
        accessibilityCapturer: AccessibilityContextCapturing =
            AccessibilityContextCapturer<LiveAXElementReader>(),
        screenshotCapturer: ScreenshotCapturing = ScreenshotCapturer(),
        captureDeadline: TimeInterval = AccessibilityContextLimits.captureDeadline
    ) {
        self.accessibilityCapturer = accessibilityCapturer
        self.screenshotCapturer = screenshotCapturer
        self.captureDeadline = captureDeadline
    }

    /// Starts the Accessibility read in the background; call it before
    /// Cmd+C so it overlaps the copy. Returns nil when App context is off, so
    /// nothing is read.
    func startAccessibilityCapture(
        _ request: AccessibilityContextRequest
    ) -> PendingAccessibilityContextCapture? {
        guard request.mode != .off else { return nil }
        return PendingAccessibilityContextCapture(
            request: request,
            capturer: accessibilityCapturer,
            queue: accessibilityQueue,
            timeout: captureDeadline
        )
    }

    func collect(
        accessibility pending: PendingAccessibilityContextCapture?,
        copiedText: String,
        screenshotMode: ScreenshotContextMode,
        screenshotTarget: ScreenshotTarget
    ) async -> CollectedContext {
        let accessibility = await pending?.result(copiedText: copiedText)
        if let accessibility = accessibility {
            appLog.log(Self.describe(accessibility))
        }

        let decision = ContextSourcePolicy.decide(
            accessibility: accessibility,
            screenshotMode: screenshotMode
        )
        let screenshot = await screenshot(
            for: decision,
            mode: screenshotMode,
            target: screenshotTarget,
            focusFrame: accessibility.flatMap(Self.fieldFrame)
        )

        let capture = accessibility.map {
            RequestCapture(
                result: $0,
                decision: decision,
                screenshotTaken: screenshot.attachment != nil
            )
        }
        return CollectedContext(
            accessibilityContext: decision.accessibilityContext,
            accessibilityFallbackReason: decision.accessibilityFallbackReason,
            screenshot: screenshot,
            capture: capture
        )
    }

    /// Where the field is, unless focus moved before the copy.
    private static func fieldFrame(
        _ result: AccessibilityContextResult
    ) -> CGRect? {
        switch result {
        case .usable(let context):
            return context.fieldFrame
        case .unusable(.selectionMismatch, _):
            return nil
        case .unusable(_, let partial):
            return partial.fieldFrame
        }
    }

    private func screenshot(
        for decision: ContextSourcePolicy.Decision,
        mode: ScreenshotContextMode,
        target: ScreenshotTarget,
        focusFrame: CGRect?
    ) async -> ScreenshotCaptureResult {
        guard decision.takesScreenshot else {
            appLog.log(
                "Screenshot: skipped/\(decision.screenshotReason.rawValue)"
            )
            return ScreenshotCaptureResult(attachment: nil, warning: nil)
        }

        let start = ProcessInfo.processInfo.systemUptime
        let result = await screenshotCapturer.capture(
            mode: mode,
            activeBundleId: target.bundleId,
            activeWindowID: target.windowID,
            cursorLocation: target.cursorLocation,
            focusFrame: focusFrame
        )
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1_000
        let outcome = result.attachment.map {
            "attached, base64Length=\($0.base64Data.count)"
        } ?? "not attached"
        appLog.log(
            "Screenshot: \(Self.format(elapsed)) ms, \(outcome), " +
            "reason=\(decision.screenshotReason.rawValue)"
        )

        if let warning = result.warning {
            appLog.log("Screenshot context warning: \(warning.message)")
        }
        return result
    }

    /// Lengths only; the captured text never reaches the log.
    private static func describe(_ result: AccessibilityContextResult) -> String {
        switch result {
        case .usable(let context):
            return "AX context: \(format(context.timings.total)) ms, usable, " +
                "mode=\(context.mode.rawValue), " +
                "beforeLength=\(context.textBeforeSelection.count), " +
                "afterLength=\(context.textAfterSelection.count), " +
                "nearbyLength=\(context.nearbyText.count)" +
                describe(context.nearbyWalk, ms: context.timings.nearby) +
                describeElectron(context)
        case .unusable(let reason, let partial):
            return "AX context: \(format(partial.timings.total)) ms, " +
                "unusable/\(reason.rawValue), mode=\(partial.mode.rawValue)" +
                describe(partial.nearbyWalk, ms: partial.timings.nearby) +
                describeElectron(partial)
        }
    }

    private static func describeElectron(
        _ context: AccessibilityContext
    ) -> String {
        context.requestedManualAccessibility
            ? ", requested AXManualAccessibility"
            : ""
    }

    private static func describe(_ walk: NearbyTextWalk?, ms: Double) -> String {
        guard let walk = walk else { return "" }
        return ", nearby: \(format(ms)) ms, nodes=\(walk.nodesVisited), " +
            "cutoff=\(walk.cutoff?.rawValue ?? "none")"
    }

    private static func format(_ milliseconds: Double) -> String {
        String(format: "%.1f", milliseconds)
    }
}
