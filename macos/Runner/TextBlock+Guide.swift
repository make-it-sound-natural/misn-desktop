import Cocoa

/// The texts of the guides that stand beside System Settings.
extension TextBlock.Style {
    static func title(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: min(20 * scale, 25), weight: .semibold),
            lineHeight: 1.3,
            color: \.ink
        )
    }

    /// The title of a narrow guide.
    static func heading(_ scale: CGFloat) -> Self {
        Self(
            font: AppFont.of(size: 15 * scale, weight: .semibold),
            lineHeight: 1.4,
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

extension TextBlock {
    /// Shows a note that has had its room all along, says it to VoiceOver, and
    /// shakes it unless macOS asks for less motion. The block has to draw into
    /// a layer.
    func showAsAlarm() {
        let isNew = isHidden
        isHidden = false
        NSAccessibility.post(
            element: window ?? self,
            notification: .announcementRequested,
            userInfo: [
                .announcement: accessibilityValue() ?? "",
                .priority: NSAccessibilityPriorityLevel.high.rawValue
            ]
        )
        guard !ReduceMotionObserver.isReduced else { return }
        if isNew {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.duration = 0.16
            fade.timingFunction = CAMediaTimingFunction(name: .default)
            layer?.add(fade, forKey: "fade")
        }
        let shake = CAKeyframeAnimation(keyPath: "transform.translation.x")
        shake.values = [0, -4, 4, -4, 4, 0]
        shake.duration = 0.3
        layer?.add(shake, forKey: "shake")
    }
}
