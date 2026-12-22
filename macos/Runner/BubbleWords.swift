import Foundation

/// What stands beside the check mark after a success.
enum BubbleWords {
    /// The check mark says it all.
    case nothing
    /// The four styles, the user can take another one.
    case styles(StyleOffer)
    /// A few words, such as «Context replaced».
    case text(String, duration: TimeInterval = 2.2)

    /// How long the bubble stays.
    var duration: TimeInterval {
        switch self {
        case .nothing: return 1.5
        case .styles: return 5
        case .text(_, let duration): return duration
        }
    }
}

/// The styles that the bubble offers after it has pasted one of them.
struct StyleOffer {
    var current: StyleTone
    let names: [StyleTone: String]
    /// Gets the style that was clicked.
    let onPick: (StyleTone) -> Void
    /// Gets true when the styles appear and false when they go.
    let onVisible: (Bool) -> Void
}
