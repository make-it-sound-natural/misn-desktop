import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// What Dart sends for the bubble.
final class BubbleTextsTests: XCTestCase {

    func testWhatIsMissingStaysEnglish() {
        let texts = BubbleTexts([
            "styles": ["Casual": "Разговорный", "Unknown": "?"],
            "copied": "Скопировано"
        ])

        XCTAssertEqual(texts.styles[.casual], "Разговорный")
        XCTAssertEqual(texts.styles[.formal], "Formal")
        XCTAssertEqual(texts.styles.count, StyleTone.allCases.count)
        XCTAssertEqual(texts.copied, "Скопировано")
        XCTAssertEqual(texts.contextReplaced, "Context replaced")
    }

    /// Dart sends one flat map.
    func testTheStylesMayStandBesideTheOtherWords() {
        let texts = BubbleTexts(["Casual": "Locker", "windowChanged": "Fenster"])

        XCTAssertEqual(texts.styles[.casual], "Locker")
        XCTAssertEqual(texts.styles[.formal], "Formal")
        XCTAssertEqual(texts.windowChanged, "Fenster")
    }

    func testTheThemeOfTheApp() {
        XCTAssertEqual(MethodChannelHandler.appearance(for: "light")?.name, .aqua)
        XCTAssertEqual(MethodChannelHandler.appearance(for: "dark")?.name, .darkAqua)
        XCTAssertNil(MethodChannelHandler.appearance(for: "system"))
    }

    func testEveryStyleHasItsOwnKeyBesideTheShortcuts() {
        let ids = StyleTone.allCases.map(\.shortcutID)

        XCTAssertEqual(StyleTone.allCases.map(\.digit), [1, 2, 3, 4])
        XCTAssertEqual(ids.compactMap(StyleTone.init(shortcutID:)), StyleTone.allCases)
        XCTAssertTrue(ids.allSatisfy { ShortcutID(rawValue: $0) == nil })
        XCTAssertNil(StyleTone(shortcutID: ShortcutID.correction.rawValue))
    }
}
