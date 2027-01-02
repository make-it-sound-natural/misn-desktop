import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// What Dart sends for the bubble.
final class BubbleTextsTests: XCTestCase {

    func testHostedBubble() {
        let reasons: [RewriteFailureReason] = [.misnSignIn, .misnQuota, .misnInput, .misnLength, .misnRate, .misnModel, .misnUnavailable]
        for reason in reasons {
            let texts = BubbleTexts([reason.rawValue: "local"])
            XCTAssertEqual(texts.word(for: reason), "local")
        }
    }

    func testGuestBubble() {
        let reasons: [RewriteFailureReason] = [.misnTerms, .misnGuest, .misnKeychain]
        for reason in reasons {
            let texts = BubbleTexts([reason.rawValue: "local"])
            XCTAssertEqual(texts.word(for: reason), "local")
        }
    }

    func testWhatIsMissingStaysEnglish() {
        let texts = BubbleTexts([
            "Casual": "Разговорный",
            "Unknown": "?",
            "copied": "Скопировано"
        ])

        XCTAssertEqual(texts.styles[.casual], "Разговорный")
        XCTAssertEqual(texts.styles[.formal], "Formal")
        XCTAssertEqual(texts.styles.count, StyleTone.allCases.count)
        XCTAssertEqual(texts.copied, "Скопировано")
        XCTAssertEqual(texts.contextReplaced, "Context replaced")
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
