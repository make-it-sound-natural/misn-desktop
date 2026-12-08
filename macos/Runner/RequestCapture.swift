import Foundation

/// Accessibility details and the context sent with a shortcut request.
struct RequestCapture: Encodable {
    /// Durations of the capture steps, in milliseconds.
    struct Timings: Encodable {
        let focusedElement: Double
        let metadata: Double
        let excerpt: Double
        let nearby: Double
        let total: Double
    }

    /// Text and labels read during the capture.
    struct Parts: Encodable {
        let windowTitle: String?
        let fieldLabel: String?
        let textBeforeSelection: String
        let textAfterSelection: String
        let nearbyText: String
    }

    /// What the walk around the focused field collected.
    struct Nearby: Encodable {
        let textLength: Int
        let nodesVisited: Int
        let cutoff: String?
    }

    /// Whether a screenshot was taken and why.
    struct Screenshot: Encodable {
        let taken: Bool
        let reason: String
    }

    /// What the field reported, to tell why its range was unusable.
    struct Field: Encodable {
        let characterCount: Int?
        /// `[location, length]` in UTF-16 units.
        let selectedRange: [Int]?
        /// The range was unusable and the whole value was read instead.
        let readWhole: Bool
        /// `[x, y, width, height]` in screen points, origin top left.
        let frame: [Double]?

        init(_ context: AccessibilityContext) {
            characterCount = context.fieldCharacterCount
            selectedRange = context.fieldSelection.map {
                [$0.location, $0.length]
            }
            readWhole = context.fieldReadWhole
            frame = context.fieldFrame.map {
                [$0.minX, $0.minY, $0.width, $0.height].map(Double.init)
            }
        }
    }

    let app: String?
    let bundleId: String?
    let role: String?
    let subrole: String?
    let mode: String
    let timingsMs: Timings
    let usable: Bool
    let unusableReason: String?
    /// Absent when the nearby walk did not run.
    let nearby: Nearby?
    /// Whether this run asked an Electron app to build its tree.
    let requestedManualAccessibility: Bool
    let screenshot: Screenshot
    let parts: Parts
    let field: Field
    /// The exact `<app_context>` block sent to the LLM. Absent when nothing
    /// was sent.
    let appContext: String?

    init(
        result: AccessibilityContextResult,
        decision: ContextSourcePolicy.Decision,
        screenshotTaken: Bool
    ) {
        let context: AccessibilityContext
        switch result {
        case .usable(let resolved):
            context = resolved
            usable = true
            unusableReason = nil
        case .unusable(let reason, let partial):
            context = partial
            usable = false
            unusableReason = reason.rawValue
        }
        appContext = decision.accessibilityContext
            .flatMap(PromptTemplates.appContextSection)

        app = context.appName
        bundleId = context.bundleId
        role = context.role
        subrole = context.subrole
        mode = context.mode.rawValue
        timingsMs = Timings(
            focusedElement: context.timings.focusedElement,
            metadata: context.timings.metadata,
            excerpt: context.timings.excerpt,
            nearby: context.timings.nearby,
            total: context.timings.total
        )
        nearby = context.nearbyWalk.map { walk in
            Nearby(
                textLength: context.nearbyText.count,
                nodesVisited: walk.nodesVisited,
                cutoff: walk.cutoff?.rawValue
            )
        }
        requestedManualAccessibility = context.requestedManualAccessibility
        field = Field(context)
        screenshot = Screenshot(
            taken: screenshotTaken,
            reason: decision.screenshotReason.rawValue
        )
        parts = Parts(
            windowTitle: context.windowTitle,
            fieldLabel: context.fieldLabel,
            textBeforeSelection: context.textBeforeSelection,
            textAfterSelection: context.textAfterSelection,
            nearbyText: context.nearbyText
        )
    }
}
