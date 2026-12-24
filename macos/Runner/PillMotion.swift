import CoreGraphics
import Foundation

/// How the bubble unfolds: the check mark is seen first, then the pill opens
/// and its words appear on the way. All numbers of time are seconds.
struct PillMotion {
    /// The check mark stands alone for so long.
    static let pause = 0.45
    static let unfolding = 0.24

    /// The room for the words beside the disc, now.
    private(set) var width: CGFloat = 0
    /// How visible the words are.
    private(set) var words: CGFloat = 0
    private var start: CGFloat = 0
    private var end: CGFloat = 0
    /// Below zero while the pill still waits.
    private var time = 0.0

    /// Opens to a width. A pill that is open already changes at once.
    mutating func open(to width: CGFloat) {
        time = end == 0 ? -Self.pause : 0
        start = self.width
        end = width
        words = 0
    }

    /// Moves on by some seconds. Returns false once nothing moves any more.
    mutating func advance(_ seconds: Double) -> Bool {
        time += seconds
        width = start + (end - start) * Self.opening.at(time / Self.unfolding)
        words = Ease.soft.at((time - 0.07) / 0.18)
        return width != end || words < 1
    }

    private static let opening = Ease(CGPoint(x: 0.4, y: 0), CGPoint(x: 0.1, y: 1))
}

/// A `cubic-bezier` curve, as the design writes it.
struct Ease {
    /// For what appears or goes.
    static let soft = Ease(CGPoint(x: 0.25, y: 0.1), CGPoint(x: 0.25, y: 1))

    private let first: CGPoint
    private let second: CGPoint

    init(_ first: CGPoint, _ second: CGPoint) {
        self.first = first
        self.second = second
    }

    /// The way that is covered after a share of the time.
    func at(_ time: Double) -> CGFloat {
        guard time > 0 else { return 0 }
        guard time < 1 else { return 1 }
        var low: CGFloat = 0
        var high: CGFloat = 1
        for _ in 0..<20 {
            let middle = (low + high) / 2
            if Self.curve(middle, first.x, second.x) < time {
                low = middle
            } else {
                high = middle
            }
        }
        return Self.curve(low, first.y, second.y)
    }

    private static func curve(_ share: CGFloat, _ one: CGFloat, _ two: CGFloat) -> CGFloat {
        let rest = 1 - share
        let sides = one * rest + two * share
        return 3 * rest * share * sides + share * share * share
    }
}
