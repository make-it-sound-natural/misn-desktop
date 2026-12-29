// Puts the pages of the app into a real macOS window frame and draws the real
// bubble. Nothing comes to the screen. draw.sh compiles this file together with
// the files of macos/Runner that draw the bubble and the title bar.
//
//   main <fonts> <texts.json> <folder with the pages> <output folder>
import Cocoa

/// Stand-ins for two types that would bring in Flutter and the log file.
struct AppLog {
    init(category: String) {}
    func log(_ text: String) {}
}
enum ReduceMotionObserver { static let isReduced = true }

/// Its buttons have their colours, as in the window that is in front.
final class FrontWindow: NSWindow {
    override var isKeyWindow: Bool { true }
    override var isMainWindow: Bool { true }
    // AppKit asks itself these before it paints the three buttons.
    @objc(_hasActiveAppearance) func hasActiveLook() -> Bool { true }
    @objc(_hasActiveControls) func hasActiveButtons() -> Bool { true }
    @objc(_hasKeyAppearance) func hasKeyLook() -> Bool { true }
    @objc(_hasMainAppearance) func hasMainLook() -> Bool { true }
    @objc(_hasActiveAppearanceForStandardWindowButton:)
    func hasActiveLook(button: UInt) -> Bool { true }

    /// The radius that the window server rounds this window with.
    var corner: CGFloat {
        let name = NSSelectorFromString("_cornerRadius")
        typealias Getter = @convention(c) (AnyObject, Selector) -> CGFloat
        return unsafeBitCast(method(for: name), to: Getter.self)(self, name)
    }
}

func makeWindow(_ size: NSSize) -> FrontWindow {
    let window = FrontWindow(
        contentRect: NSRect(origin: .zero, size: size),
        styleMask: [.titled, .closable, .miniaturizable, .resizable],
        backing: .buffered,
        defer: true
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    return window
}

func bitmap(_ size: NSSize) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
    )!.retagging(with: .sRGB)!
    rep.size = size
    return rep
}

func draw(_ size: NSSize, _ body: (CGContext) -> Void) -> NSBitmapImageRep {
    let rep = bitmap(size)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    body(context.cgContext)
    NSGraphicsContext.restoreGraphicsState()
    return rep
}

/// Everything in the window, its frame and its buttons included.
func picture(of window: NSWindow) -> NSBitmapImageRep {
    let whole = window.contentView!.superview!
    window.layoutIfNeeded()
    whole.layoutSubtreeIfNeeded()
    let rep = bitmap(whole.bounds.size)
    whole.cacheDisplay(in: whole.bounds, to: rep)
    return rep
}

/// The window server rounds the corners and adds the shadow, so a view does not
/// have them. The shadow is drawn to look like the one of macOS.
let room = NSEdgeInsets(top: 40, left: 56, bottom: 88, right: 56)

func rounded(_ rect: NSRect, _ corner: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)
}

func withShadow(
    _ window: NSBitmapImageRep,
    corner: CGFloat,
    extra: ((CGContext, NSRect) -> Void)? = nil
) -> NSBitmapImageRep {
    let size = NSSize(
        width: window.size.width + room.left + room.right,
        height: window.size.height + room.top + room.bottom
    )
    return draw(size) { context in
        let place = NSRect(origin: NSPoint(x: room.left, y: room.bottom), size: window.size)
        let shape = rounded(place, corner)
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -28),
            blur: 56,
            color: NSColor.black.withAlphaComponent(0.32).cgColor
        )
        context.addPath(shape)
        context.setFillColor(.white)
        context.fillPath()
        context.restoreGState()
        context.saveGState()
        context.addPath(shape)
        context.clip()
        window.draw(in: place)
        context.restoreGState()
        context.addPath(rounded(place.insetBy(dx: -0.25, dy: -0.25), corner))
        context.setStrokeColor(NSColor.black.withAlphaComponent(0.18).cgColor)
        context.setLineWidth(0.5)
        context.strokePath()
        extra?(context, place)
    }
}

func save(_ rep: NSBitmapImageRep, as name: String) {
    let url = URL(fileURLWithPath: output).appendingPathComponent(name)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
    print("\(name): \(rep.pixelsWide)×\(rep.pixelsHigh)")
}

/// The bubble as `StatusBubble.unfoldStyles` shows it.
func bubble(_ tone: StyleTone) -> BubbleView {
    let palette = BubblePalette.light
    let view = BubbleView()
    view.setGround(palette)
    let names = Dictionary(uniqueKeysWithValues: StyleTone.allCases.map { ($0, $0.rawValue) })
    let keys = StyleKeysView(current: tone, names: names, palette: palette)
    view.show(.success, colors: MarkView.Colors(
        ring: palette.ring, wave: palette.ink, result: palette.hue(tone).line
    ), animated: false)
    view.unfold(keys, toLeft: false, animated: false)
    return view
}

let arguments = CommandLine.arguments
let (fonts, texts, pages, output) = (arguments[1], arguments[2], arguments[3], arguments[4])
for file in try! FileManager.default.contentsOfDirectory(atPath: fonts) where file.hasSuffix(".ttf") {
    CTFontManagerRegisterFontsForURL(URL(fileURLWithPath: fonts + "/" + file) as CFURL, .process, nil)
}
// No icon in the Dock, no menu, and nothing comes to the front.
NSApplication.shared.setActivationPolicy(.prohibited)
NSApp.appearance = NSAppearance(named: .aqua)

for (name, result) in [
    ("rewrite", "rewrite-window.png"), ("settings", "settings-ai-provider.png")
] {
    let image = NSImage(contentsOfFile: "\(pages)/page-\(name).png")!
    let pixels = image.representations[0]
    let size = NSSize(width: pixels.pixelsWide / 2, height: pixels.pixelsHigh / 2)
    image.size = size
    let window = makeWindow(size)
    WindowTitleBar.clear(window)
    window.setFrame(NSRect(origin: .zero, size: size), display: false)
    let page = NSImageView(frame: NSRect(origin: .zero, size: size))
    page.image = image
    page.imageScaling = .scaleNone
    window.contentView = page
    save(withShadow(picture(of: window), corner: window.corner), as: result)
}

/// A plain text window that stands for another app, with the text that the
/// rewrite has left in it, the pointer, and the bubble where the app puts it.
do {
    let file = try! Data(contentsOf: URL(fileURLWithPath: texts))
    let words = try! JSONSerialization.jsonObject(with: file) as! [String: Any]
    let pasted = (words["styles"] as! [String: String])["Balanced"]!
    let size = NSSize(width: 760, height: 260)
    let window = makeWindow(size)
    window.title = words["title"] as! String
    let text = NSTextView(frame: window.contentView!.bounds)
    text.textContainerInset = NSSize(width: 18, height: 18)
    text.font = .systemFont(ofSize: 17)
    text.textColor = .textColor
    text.string = pasted
    let spacing = NSMutableParagraphStyle()
    spacing.lineSpacing = 5
    text.textStorage!.addAttribute(
        .paragraphStyle, value: spacing,
        range: NSRange(location: 0, length: text.textStorage!.length)
    )
    window.contentView = text
    text.layoutManager!.ensureLayout(for: text.textContainer!)

    let palette = BubblePalette.light
    let sample = bubble(.balanced)
    let holder = NSWindow(
        contentRect: sample.frame, styleMask: [.borderless], backing: .buffered, defer: true
    )
    holder.isReleasedWhenClosed = false
    holder.backgroundColor = .clear
    holder.isOpaque = false
    holder.contentView = sample
    sample.layoutSubtreeIfNeeded()
    let drawn = bitmap(sample.bounds.size)
    sample.cacheDisplay(in: sample.bounds, to: drawn)

    save(withShadow(picture(of: window), corner: window.corner) { context, place in
        let pointer = NSPoint(x: place.minX + 300, y: place.minY + 118)
        // As in StatusBubble.discFrame and updatePosition.
        let origin = NSPoint(
            x: pointer.x + 15 - BubbleView.reach,
            y: pointer.y - 15 - BubbleView.disc - BubbleView.margin
        )
        // cacheDisplay leaves the shadow of a layer out. These are its values;
        // Core Graphics counts the softness twice as large as a layer does.
        let pill = sample.pill.frame.offsetBy(dx: origin.x, dy: origin.y)
        let shadow = palette.shadow
        context.saveGState()
        context.setShadow(
            offset: CGSize(width: 0, height: -shadow.drop * 2),
            blur: shadow.radius * 2 * 2,
            color: shadow.color.withAlphaComponent(CGFloat(shadow.opacity)).cgColor
        )
        context.addPath(rounded(pill, BubbleView.disc / 2))
        context.setFillColor(.white)
        context.fillPath()
        context.restoreGState()
        drawn.draw(
            in: NSRect(origin: origin, size: drawn.size), from: .zero,
            operation: .sourceOver, fraction: 1, respectFlipped: false, hints: nil
        )
        let arrow = NSCursor.arrow
        arrow.image.draw(at: NSPoint(
            x: pointer.x - arrow.hotSpot.x,
            y: pointer.y - arrow.image.size.height + arrow.hotSpot.y
        ), from: .zero, operation: .sourceOver, fraction: 1)
    }, as: "style-bubble.png")
}
