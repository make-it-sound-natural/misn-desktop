import Cocoa
import XCTest
@testable import Make_It_Sound_Natural

/// AppKit draws with the font of the pages.
final class AppFontTests: XCTestCase {
    func testFindsEveryWeightThatTheDesignUses() {
        let faces: [NSFont.Weight: String] = [
            .regular: "Rubik-Regular",
            .medium: "Rubik-Medium",
            .semibold: "Rubik-SemiBold"
        ]
        for (weight, face) in faces {
            let font = AppFont.of(size: 13.5, weight: weight)
            XCTAssertEqual(font.fontName, face)
            XCTAssertEqual(font.pointSize, 13.5)
        }
    }
}
