import Cocoa

/// The font of the design for the parts of the app that AppKit draws.
enum AppFont {
    static func of(size: CGFloat, weight: NSFont.Weight) -> NSFont {
        _ = registration
        let descriptor = NSFontDescriptor(fontAttributes: [
            .family: "Rubik",
            .traits: [NSFontDescriptor.TraitKey.weight: weight]
        ])
        guard let font = NSFont(descriptor: descriptor, size: size),
              font.familyName == "Rubik" else {
            return .systemFont(ofSize: size, weight: weight)
        }
        return font
    }

    /// Flutter has the files of the font and keeps them to itself. AppKit gets
    /// them when it needs the font for the first time.
    private static let registration: Void = {
        let appLog = AppLog(category: "AppFont")
        let folder = Bundle.main.privateFrameworksURL?
            .appendingPathComponent("App.framework/Resources/flutter_assets/assets/fonts")
        let files = folder.flatMap {
            try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)
        }
        guard let files else {
            appLog.log("The folder with the fonts is missing")
            return
        }
        for file in files where file.pathExtension == "ttf" {
            // Also false when the user has installed the font. It is there then.
            if !CTFontManagerRegisterFontsForURL(file as CFURL, .process, nil) {
                appLog.log("Could not register \(file.lastPathComponent)")
            }
        }
    }()
}
