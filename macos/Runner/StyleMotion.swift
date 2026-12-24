import Foundation

/// How the bubble goes from one style to another: the frame slides to the next
/// key, the last name goes, and only then the new one comes. All numbers of
/// time are seconds.
struct StyleMotion {
    static let sliding = 0.24
    private static let going = 0.08
    /// The new name starts after `pause` and needs `coming`.
    private static let pause = 0.06
    private static let coming = 0.14

    /// Where the frame stands, in keys.
    private(set) var frame: Double
    /// How visible the name of each style is.
    private(set) var names: [StyleTone: Double]

    /// The styles that have a key, in the order of the keys.
    private let tones: [StyleTone]
    private var framed: StyleTone
    private var frameBefore: Double
    private var frameTime = Double.infinity
    private var named: StyleTone
    private var namesBefore: [StyleTone: Double]
    private var nameTime = Double.infinity

    /// Stands still on a style.
    init(at tone: StyleTone, among tones: [StyleTone] = StyleTone.allCases) {
        self.tones = tones
        framed = tone
        named = tone
        frame = Self.place(of: tone, among: tones)
        names = [tone: 1]
        frameBefore = frame
        namesBefore = names
    }

    /// Sets out from where the frame and the names are now.
    ///
    /// - Parameters:
    ///   - current: The style that gets the frame.
    ///   - shown: The style whose name is seen, such as the one under the
    ///     pointer.
    mutating func go(to current: StyleTone, naming shown: StyleTone) {
        if framed != current {
            framed = current
            frameBefore = frame
            frameTime = 0
        }
        if named != shown {
            named = shown
            namesBefore = names
            nameTime = 0
        }
    }

    /// Moves on by some seconds. Returns false once nothing moves any more.
    mutating func advance(_ seconds: Double) -> Bool {
        frameTime += seconds
        nameTime += seconds
        let way = Self.place(of: framed, among: tones) - frameBefore
        frame = frameBefore + way * Self.slide.at(frameTime / Self.sliding)
        let gone = Ease.soft.at(nameTime / Self.going)
        let come = Ease.soft.at((nameTime - Self.pause) / Self.coming)
        for tone in tones {
            let before = namesBefore[tone] ?? 0
            names[tone] = tone == named ? before + (1 - before) * come : before * (1 - gone)
        }
        return frameTime < Self.sliding || nameTime < Self.pause + Self.coming
    }

    private static let slide = Ease(CGPoint(x: 0.3, y: 0.7), CGPoint(x: 0.2, y: 1))

    private static func place(of tone: StyleTone, among tones: [StyleTone]) -> Double {
        Double(tones.firstIndex(of: tone) ?? 0)
    }
}
