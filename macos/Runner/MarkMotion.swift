import CoreGraphics
import Foundation

/// What the mark in the bubble shows.
enum MarkPose: CaseIterable {
    /// The ring turns and the wave flows.
    case running
    /// The wave has turned into a check mark.
    case success
    /// The wave is a flat line.
    case cancelled
    /// The ring is broken around an exclamation mark.
    case error
}

/// The ring and the wave of the logo on their way to a pose.
///
/// Every value approaches its target from where it is, so a change of the pose
/// never makes anything jump. The same movement as `AppMark` in
/// `lib/widgets/app_mark.dart`: keep the numbers equal.
struct MarkMotion {
    /// The drawing is this many units wide, with its centre at zero.
    static let box: CGFloat = 62
    static let ringWidth: CGFloat = 5.6
    static let lineWidth: CGFloat = 5.4

    private static let points = 80
    private static let radius = 28.0
    /// Where the ring breaks, in degrees.
    private static let breakAngle = -38.0
    private static let turn = 2 * Double.pi
    /// How fast the wave flows under the pointer in the window, in periods per
    /// second. The bubble only needs it for `hold`.
    private static let slowFlow = 0.55

    private var gap = 0.0
    private var amplitude = 1.0
    private var spin = 0.0
    private var flow = 0.0
    private var crack = 0.0
    /// How far the wave has turned into `sign`.
    private var morph = 0.0
    private var sign: [CGPoint]?
    /// Of the ring, in degrees.
    private var angle = 0.0
    /// Of the wave, in periods.
    private var phase = 0.0
    private var clock = 0.0
    /// How far the colours have turned into the one colour of a result.
    private(set) var tint = 0.0

    /// The mark at rest in a pose.
    init(at pose: MarkPose) {
        let target = Target(pose)
        gap = target.gap
        amplitude = target.amplitude
        spin = target.spin
        flow = target.flow
        crack = target.crack
        sign = target.sign
        morph = target.morph
        angle = target.restAngle
        tint = target.tint
    }

    /// Moves on by some seconds. Returns false once the pose is reached; the
    /// running mark never is.
    mutating func advance(to pose: MarkPose, seconds: Double) -> Bool {
        let target = Target(pose)
        if let next = target.sign { sign = next }
        gap = Self.approach(gap, target.gap, seconds, 0.1)
        // Between a wave and a sign the line is flat for a moment: it folds, it
        // never tangles.
        amplitude = Self.approach(
            amplitude,
            morph > 0.3 ? 0 : target.amplitude,
            seconds,
            target.sign == nil ? 0.09 : 0.035
        )
        if target.sign == nil || amplitude < 0.2 {
            morph = Self.approach(morph, target.morph, seconds, 0.06)
        }
        crack = Self.approach(crack, target.crack, seconds, 0.07)
        spin = Self.approach(spin, target.spin, seconds, 0.16)
        flow = Self.approach(flow, target.flow, seconds, 0.12)
        tint = Self.approach(tint, target.tint, seconds, 0.05)
        clock += seconds
        angle += spin * 360 * seconds
        phase += flow * seconds
        if target.spin == 0 {
            // Runs out to the end of the turn, never back.
            let rest = (angle / 360 - 0.02).rounded(.up) * 360 + target.restAngle
            angle = Self.approach(angle, rest, seconds, 0.2, closeEnough: 0.1)
        }
        if target.flow == 0 {
            phase = Self.approach(phase, (phase + 0.3).rounded(), seconds, 0.16)
        }
        if morph == 0 { sign = nil }
        return !isAtRest(in: target)
    }

    private func isAtRest(in target: Target) -> Bool {
        let isStill = target.spin == 0 && target.flow == 0 && spin == 0 && flow == 0
        let hasShape = gap == target.gap && amplitude == target.amplitude
            && morph == target.morph && crack == target.crack && tint == target.tint
        return isStill && hasShape
            && (angle - target.restAngle).truncatingRemainder(dividingBy: 360) == 0
            && phase.truncatingRemainder(dividingBy: 1) == 0
    }

    /// Moves a value towards its target; `tau` is the time in which it covers
    /// two thirds of the way. It arrives once it is `closeEnough` to see no
    /// difference.
    static func approach(
        _ value: Double,
        _ target: Double,
        _ seconds: Double,
        _ tau: Double,
        closeEnough: Double = 0.003
    ) -> Double {
        let next = target + (value - target) * exp(-seconds / tau)
        return abs(next - target) < closeEnough ? target : next
    }

    // MARK: - Shapes, y pointing down

    /// One of the six arcs of the ring, clockwise from the right.
    func arc(_ index: Int) -> CGPath {
        let split = 17 * crack
        let from = 60 * Double(index) + gap + (index % 3 == 0 ? split : 0)
        let end = 60 * Double(index + 1) - gap - (index % 3 == 2 ? split : 0)
        let path = CGMutablePath()
        path.addArc(
            center: CGPoint(x: 0, y: (index < 3 ? 2.2 : -2.2) * crack),
            radius: Self.radius,
            startAngle: from / 360 * Self.turn,
            endAngle: end / 360 * Self.turn,
            clockwise: false
        )
        var rotation = CGAffineTransform(rotationAngle: angle / 360 * Self.turn)
        return path.copy(using: &rotation) ?? path
    }

    /// How firmly the ends of the wave are held, from 0 to 1.
    ///
    /// Like those of a string they stay put as long as it flows, and after that
    /// until it is nearly home. If they swung, they would hit the ring.
    private var hold: Double {
        let toHome = abs(phase - phase.rounded())
        return 1 - max(0, 1 - flow / Self.slowFlow) * max(0, 1 - 5 * toHome)
    }

    /// The wave, or the sign it has turned into.
    var line: CGPath {
        let breath = 1 + flow * 0.38 * sin(Self.turn * clock * 1.15) - flow * 0.12
        let hold = hold
        let path = CGMutablePath()
        for index in 0...Self.points {
            let along = Double(index) / Double(Self.points)
            let share = 1 - hold * pow(2 * along - 1, 4)
            var point = CGPoint(
                x: (along - 0.5) * 42,
                y: -12.9 * amplitude * breath * sin(Self.turn * (along - phase)) * share
            )
            if let sign {
                point.x += (sign[index].x - point.x) * morph
                point.y += (sign[index].y - point.y) * morph
            }
            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        return path
    }

    /// The dot of the exclamation mark.
    var dot: CGPath {
        let size = 3.2 * crack
        return CGPath(
            ellipseIn: CGRect(x: -size, y: 12.8 - size, width: 2 * size, height: 2 * size),
            transform: nil
        )
    }
}

extension MarkMotion {
    /// Where the values of a pose come to rest.
    private struct Target {
        var gap = 0.0
        var amplitude = 0.0
        var spin = 0.0
        var flow = 0.0
        var crack = 0.0
        var sign: [CGPoint]?
        var tint = 1.0

        var morph: Double { sign == nil ? 0 : 1 }
        var restAngle: Double { crack > 0 ? MarkMotion.breakAngle : 0 }

        init(_ pose: MarkPose) {
            switch pose {
            case .running:
                gap = 8.5
                amplitude = 1
                spin = 0.55
                flow = 1
                tint = 0
            case .success:
                sign = MarkMotion.check
            case .cancelled:
                break
            case .error:
                sign = MarkMotion.bang
                crack = 1
            }
        }
    }

    private static let check = spread([
        (CGPoint(x: -13.4, y: 0.8), 0),
        (CGPoint(x: -4.4, y: 9.8), 0.325),
        (CGPoint(x: 14, y: -9.8), 0.675)
    ])
    private static let bang = spread([
        (CGPoint(x: 0, y: -14.2), 0),
        (CGPoint(x: 0, y: 3.4), 1)
    ])

    /// A sign as evenly spread points, so that the wave can turn into it. Every
    /// corner says which share of the points leads up to it.
    private static func spread(_ corners: [(point: CGPoint, share: Double)]) -> [CGPoint] {
        var result = [corners[0].point]
        for (from, end) in zip(corners, corners.dropFirst()) {
            let count = Int((end.share * Double(points)).rounded())
            for step in 1...count {
                let part = CGFloat(step) / CGFloat(count)
                result.append(CGPoint(
                    x: from.point.x + (end.point.x - from.point.x) * part,
                    y: from.point.y + (end.point.y - from.point.y) * part
                ))
            }
        }
        return result
    }
}
