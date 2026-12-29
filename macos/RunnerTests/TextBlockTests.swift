import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// Where a text goes on in the next line. The widths and sizes are not those of
/// one window: most cases hold for any.
final class TextBlockTests: XCTestCase {
    private let width: CGFloat = 428

    /// The lines as they are drawn. `scale` is the text size of the app.
    private func lines(
        _ text: String,
        isTitle: Bool = false,
        scale: CGFloat = 1
    ) -> [String] {
        let font = isTitle
            ? AppFont.of(size: min(20 * scale, 25), weight: .semibold)
            : AppFont.of(size: 13.5 * scale, weight: .regular)
        let breaker = LineBreaker(text, font: font)
        let lines = isTitle ? breaker.balanced(in: width) : breaker.tidy(in: width)
        return lines.map { line in
            let range = CTLineGetStringRange(line)
            return (text as NSString).substring(
                with: NSRange(location: range.location, length: range.length)
            )
        }
    }

    func testATitleGetsLinesOfAboutTheSameLength() {
        XCTAssertEqual(
            lines("Требуется разрешение на запись экрана", isTitle: true, scale: 20 / 14),
            ["Требуется разрешение", "на запись экрана"]
        )
    }

    func testBalancingKeepsALongWordWhole() {
        // The title of the permission guide at the biggest text size.
        let title = "Bedienungshilfen erlauben"
        let font = AppFont.of(size: 15 * 20 / 14, weight: .semibold)

        let lengths = LineBreaker(title, font: font).balanced(in: 280).map {
            CTLineGetStringRange($0).length
        }

        XCTAssertEqual(lengths, ["Bedienungshilfen".count, "erlauben".count])
    }

    func testAShortTitleStaysInOneLine() {
        XCTAssertEqual(
            lines("Screen Recording permission required", isTitle: true),
            ["Screen Recording permission required"]
        )
    }

    func testNoWordStandsAloneInTheLastLine() {
        XCTAssertEqual(
            lines("Enable Make It Sound Natural in Screen Recording, then check again."),
            ["Enable Make It Sound Natural in Screen Recording, then", "check again."]
        )
    }

    func testOtherLinesAreAsFullAsPossible() {
        XCTAssertEqual(
            lines("Включите Make It Sound Natural в настройках записи экрана, затем проверьте снова."),
            ["Включите Make It Sound Natural в настройках записи экрана,", "затем проверьте снова."]
        )
    }

    /// Moving a word down would push the last line past the edge.
    func testNoWordMovesToALastLineThatCannotHoldIt() {
        let name = "MISN Nightly 2026-12-29"
        // With this name the word before the last one does not fit beside it.
        let room: CGFloat = 156
        let font = AppFont.of(size: 13.5 * 20 / 14, weight: .medium)

        let broken = LineBreaker(name, font: font).tidy(in: room)

        XCTAssertGreaterThan(broken.count, 1)
        for line in broken {
            XCTAssertLessThanOrEqual(line.width, room)
        }
    }

    func testATextWithoutSpacesKeepsItsFullLines() {
        let text = String(repeating: "在屏幕录制中启用此应用", count: 4)

        let broken = lines(text)

        XCTAssertEqual(broken.count, 2)
        XCTAssertEqual(broken.joined(), text)
        XCTAssertGreaterThan(broken[0].count, broken[1].count)
    }

    func testAnEmptyTextHasNoLines() {
        XCTAssertEqual(lines(""), [])
        XCTAssertEqual(lines("", isTitle: true), [])
    }

    func testArabicStandsAtTheRightEdgeInEveryLine() throws {
        let block = TextBlock(
            "فعّل Make It Sound Natural في تسجيل الشاشة، ثم تحقق مرة أخرى.",
            style: TextBlock.Style(
                font: AppFont.of(size: 13.5 * 20 / 14, weight: .regular),
                lineHeight: 1.45,
                color: \.ink
            ),
            width: width,
            isRightToLeft: true
        )
        let picture = try block.picture()
        let half = picture.pixelsHigh / 2

        for rows in [0..<half, half..<picture.pixelsHigh] {
            let last = try XCTUnwrap((0..<picture.pixelsWide).last { column in
                rows.contains { (picture.colorAt(x: column, y: $0)?.alphaComponent ?? 0) > 0.5 }
            })
            XCTAssertLessThan(picture.pixelsWide - last, 6)
        }
    }

    func testVoiceOverGetsTheWholeText() {
        let block = TextBlock(
            "Check again",
            style: TextBlock.Style(font: .systemFont(ofSize: 13), lineHeight: 1.4, color: \.ink),
            width: 40
        )

        XCTAssertTrue(block.isAccessibilityElement())
        XCTAssertEqual(block.accessibilityRole(), .staticText)
        XCTAssertEqual(block.accessibilityValue() as? String, "Check again")
    }
}
