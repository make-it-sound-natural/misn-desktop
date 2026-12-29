import AppKit
import XCTest
@testable import Make_It_Sound_Natural

final class ScreenshotCapturerTests: XCTestCase {
    func testOffModeSkipsCapture() async {
        let capturer = ScreenshotCapturer()
        let result = await capturer.capture(
            mode: .off,
            activeBundleId: "com.example.app",
            activeWindowID: 10,
            cursorLocation: .zero,
            focusFrame: nil
        )

        XCTAssertNil(result.attachment)
        XCTAssertNil(result.warning)
    }

    /// A chat composer on the right of a window with a sidebar: the column
    /// above it, down to just below the field.
    func testFocusFrameIsTheColumnAboveTheField() {
        let window = CGRect(x: 0, y: 30, width: 1_600, height: 930)
        let field = CGRect(x: 600, y: 800, width: 980, height: 60)

        let focus = ScreenshotCaptureSelection.focusFrame(
            windowFrame: window,
            fieldFrame: field
        )

        XCTAssertEqual(focus, CGRect(x: 576, y: 30, width: 1_024, height: 854))
    }

    func testNarrowFieldGetsTheMinimumWidthInsideTheWindow() {
        let window = CGRect(x: 0, y: 0, width: 1_000, height: 800)
        let field = CGRect(x: 850, y: 400, width: 100, height: 30)

        let focus = ScreenshotCaptureSelection.focusFrame(
            windowFrame: window,
            fieldFrame: field
        )

        XCTAssertEqual(focus, CGRect(x: 580, y: 0, width: 420, height: 454))
    }

    /// Most of the window is on the right display, the field on the left
    /// one: the crop is taken from the left display, not clipped to the
    /// sliver of it on the right.
    func testCapturedAreaTakesTheDisplayOfTheCropAroundTheField() {
        let displays = [
            ScreenshotDisplayCandidate(
                displayID: 100,
                frame: CGRect(x: 0, y: 0, width: 1_440, height: 900)
            ),
            ScreenshotDisplayCandidate(
                displayID: 200,
                frame: CGRect(x: 1_440, y: 0, width: 1_440, height: 900)
            )
        ]
        let window = CGRect(x: 1_000, y: 0, width: 1_000, height: 800)
        let field = CGRect(x: 1_050, y: 700, width: 200, height: 30)

        let area = ScreenshotCaptureSelection.capturedArea(
            windowFrame: window,
            fieldFrame: field,
            screenDisplays: displays,
            fallbackDisplayID: 200
        )
        let whole = ScreenshotCaptureSelection.capturedArea(
            windowFrame: window,
            fieldFrame: nil,
            screenDisplays: displays,
            fallbackDisplayID: 200
        )

        XCTAssertEqual(
            area.frame,
            CGRect(x: 1_000, y: 0, width: 470, height: 754)
        )
        XCTAssertEqual(area.displayID, 100)
        XCTAssertEqual(whole.frame, window)
        XCTAssertEqual(whole.displayID, 200)
    }

    func testFieldOutsideTheWindowHasNoFocusFrame() {
        XCTAssertNil(ScreenshotCaptureSelection.focusFrame(
            windowFrame: CGRect(x: 0, y: 0, width: 800, height: 600),
            fieldFrame: CGRect(x: 900, y: 100, width: 200, height: 30)
        ))
    }

    func testUnsupportedMacOSWarningMessageIsStable() {
        XCTAssertEqual(
            ScreenshotCaptureWarning.unsupportedMacOS.message,
            "Screenshot context requires macOS 14.0 or later."
        )
    }

    func testScreenshotOutputDimensionsPreserveAspectRatioWhenDownscaling() {
        let dimensions = ScreenshotCaptureSizing.outputDimensions(
            contentRect: CGRect(x: 0, y: 0, width: 2_000, height: 1_000),
            pointPixelScale: 2,
            maxDimension: 1_600
        )

        XCTAssertEqual(dimensions.width, 1_600)
        XCTAssertEqual(dimensions.height, 800)
    }

    func testScreenshotOutputDimensionsUseNativeSizeWhenSmallEnough() {
        let dimensions = ScreenshotCaptureSizing.outputDimensions(
            contentRect: CGRect(x: 0, y: 0, width: 500, height: 300),
            pointPixelScale: 2,
            maxDimension: 1_600
        )

        XCTAssertEqual(dimensions.width, 1_000)
        XCTAssertEqual(dimensions.height, 600)
    }

    func testPermissionCheckGrantsOffModeWithoutLooking() {
        let status = ScreenRecordingPermission.check(
            for: .off,
            probe: ScreenRecordingPermissionProbe(
                isSupported: { XCTFail("Off mode needs no screenshot"); return false },
                preflight: { XCTFail("Off mode should not preflight"); return false }
            )
        )

        XCTAssertEqual(status, .granted)
    }

    func testPermissionCheckReturnsUnsupported() {
        let status = ScreenRecordingPermission.check(
            for: .fullScreen,
            probe: ScreenRecordingPermissionProbe(
                isSupported: { false },
                preflight: { XCTFail("Unsupported OS should not preflight"); return false }
            )
        )

        XCTAssertEqual(status, .unsupported)
    }

    func testPermissionCheckReturnsWhatMacOSSays() {
        func status(hasAccess: Bool) -> ScreenRecordingPermissionStatus {
            ScreenRecordingPermission.check(
                for: .fullScreen,
                probe: ScreenRecordingPermissionProbe(
                    isSupported: { true },
                    preflight: { hasAccess }
                )
            )
        }

        XCTAssertEqual(status(hasAccess: true), .granted)
        XCTAssertEqual(status(hasAccess: false), .manualGrantRequired)
    }

    func testSelectedDisplayUsesCursorContainingFrame() {
        let displays = [
            ScreenshotDisplayCandidate(
                displayID: 100,
                frame: CGRect(x: 0, y: 0, width: 1440, height: 900)
            ),
            ScreenshotDisplayCandidate(
                displayID: 200,
                frame: CGRect(x: 1440, y: 0, width: 1440, height: 900)
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedDisplayID(
            cursorLocation: NSPoint(x: 1600, y: 400),
            screenDisplays: displays,
            fallbackDisplayID: 100
        )

        XCTAssertEqual(selected, 200)
    }

    func testSelectedDisplayFallsBackWhenCursorIsUnavailable() {
        let displays = [
            ScreenshotDisplayCandidate(
                displayID: 100,
                frame: CGRect(x: 0, y: 0, width: 1440, height: 900)
            ),
            ScreenshotDisplayCandidate(
                displayID: 200,
                frame: CGRect(x: 1440, y: 0, width: 1440, height: 900)
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedDisplayID(
            cursorLocation: nil,
            screenDisplays: displays,
            fallbackDisplayID: 100
        )

        XCTAssertEqual(selected, 100)
    }

    func testSelectedDisplayUsesLargestWindowIntersection() {
        let displays = [
            ScreenshotDisplayCandidate(
                displayID: 100,
                frame: CGRect(x: 0, y: 0, width: 1440, height: 900)
            ),
            ScreenshotDisplayCandidate(
                displayID: 200,
                frame: CGRect(x: 1440, y: 0, width: 1440, height: 900)
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedDisplayID(
            windowFrame: CGRect(x: 1300, y: 100, width: 500, height: 500),
            screenDisplays: displays,
            fallbackDisplayID: 100
        )

        XCTAssertEqual(selected, 200)
    }

    func testSelectedDisplayForWindowFallsBackWithoutIntersection() {
        let displays = [
            ScreenshotDisplayCandidate(
                displayID: 100,
                frame: CGRect(x: 0, y: 0, width: 1440, height: 900)
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedDisplayID(
            windowFrame: CGRect(x: 2000, y: 2000, width: 500, height: 500),
            screenDisplays: displays,
            fallbackDisplayID: 100
        )

        XCTAssertEqual(selected, 100)
    }

    func testVisibleSourceRectKeepsFullyVisibleWindow() throws {
        let result = try XCTUnwrap(
            ScreenshotCaptureSelection.visibleSourceRect(
                windowFrame: CGRect(x: 100, y: 120, width: 400, height: 300),
                displayFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800),
                filterContentRect: CGRect(x: 0, y: 0, width: 1_000, height: 800)
            )
        )

        XCTAssertEqual(result.rect, CGRect(x: 100, y: 120, width: 400, height: 300))
        XCTAssertFalse(result.isClipped)
    }

    func testVisibleSourceRectClipsRightEdge() throws {
        let result = try XCTUnwrap(
            ScreenshotCaptureSelection.visibleSourceRect(
                windowFrame: CGRect(x: 800, y: 100, width: 300, height: 200),
                displayFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800),
                filterContentRect: CGRect(x: 0, y: 0, width: 1_000, height: 800)
            )
        )

        XCTAssertEqual(result.rect, CGRect(x: 800, y: 100, width: 200, height: 200))
        XCTAssertTrue(result.isClipped)
    }

    func testVisibleSourceRectClipsLeftTopAndBottomEdges() throws {
        let filterRect = CGRect(x: 0, y: 0, width: 1_000, height: 800)
        let displayFrame = CGRect(x: 0, y: 0, width: 1_000, height: 800)

        let left = try XCTUnwrap(
            ScreenshotCaptureSelection.visibleSourceRect(
                windowFrame: CGRect(x: -100, y: 100, width: 300, height: 200),
                displayFrame: displayFrame,
                filterContentRect: filterRect
            )
        )
        let top = try XCTUnwrap(
            ScreenshotCaptureSelection.visibleSourceRect(
                windowFrame: CGRect(x: 100, y: -50, width: 300, height: 200),
                displayFrame: displayFrame,
                filterContentRect: filterRect
            )
        )
        let bottom = try XCTUnwrap(
            ScreenshotCaptureSelection.visibleSourceRect(
                windowFrame: CGRect(x: 100, y: 700, width: 300, height: 200),
                displayFrame: displayFrame,
                filterContentRect: filterRect
            )
        )

        XCTAssertEqual(left.rect, CGRect(x: 0, y: 100, width: 200, height: 200))
        XCTAssertEqual(top.rect, CGRect(x: 100, y: 0, width: 300, height: 150))
        XCTAssertEqual(bottom.rect, CGRect(x: 100, y: 700, width: 300, height: 100))
        XCTAssertTrue(left.isClipped)
        XCTAssertTrue(top.isClipped)
        XCTAssertTrue(bottom.isClipped)
    }

    func testVisibleSourceRectReturnsNilWhenWindowIsOutsideDisplay() {
        let result = ScreenshotCaptureSelection.visibleSourceRect(
            windowFrame: CGRect(x: 1_200, y: 100, width: 300, height: 200),
            displayFrame: CGRect(x: 0, y: 0, width: 1_000, height: 800),
            filterContentRect: CGRect(x: 0, y: 0, width: 1_000, height: 800)
        )

        XCTAssertNil(result)
    }

    func testVisibleSourceRectConvertsToFilterCoordinates() throws {
        let result = try XCTUnwrap(
            ScreenshotCaptureSelection.visibleSourceRect(
                windowFrame: CGRect(x: 120, y: 70, width: 300, height: 200),
                displayFrame: CGRect(x: 100, y: 50, width: 1_000, height: 800),
                filterContentRect: CGRect(x: 10, y: 20, width: 1_000, height: 800)
            )
        )

        XCTAssertEqual(result.rect, CGRect(x: 30, y: 40, width: 300, height: 200))
        XCTAssertFalse(result.isClipped)
    }

    func testSelectedWindowUsesCursorWhenFocusedIDMissing() {
        let windows = [
            ScreenshotWindowCandidate(
                windowID: 10,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: CGRect(x: 0, y: 0, width: 400, height: 300)
            ),
            ScreenshotWindowCandidate(
                windowID: 20,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: CGRect(x: 500, y: 0, width: 400, height: 300)
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedWindowID(
            activeBundleId: "com.example.app",
            activeWindowID: nil,
            cursorLocation: NSPoint(x: 100, y: 100),
            windowCandidates: windows
        )

        XCTAssertEqual(selected, 10)
    }

    func testSelectedWindowUsesFocusedWindowID() {
        let windows = [
            ScreenshotWindowCandidate(
                windowID: 10,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: nil
            ),
            ScreenshotWindowCandidate(
                windowID: 20,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: nil
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedWindowID(
            activeBundleId: "com.example.app",
            activeWindowID: 20,
            windowCandidates: windows
        )

        XCTAssertEqual(selected, 20)
    }

    func testSelectedWindowFailsClosedForAmbiguousAppWindows() {
        let windows = [
            ScreenshotWindowCandidate(
                windowID: 10,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: nil
            ),
            ScreenshotWindowCandidate(
                windowID: 20,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: nil
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedWindowID(
            activeBundleId: "com.example.app",
            activeWindowID: nil,
            windowCandidates: windows
        )

        XCTAssertNil(selected)
    }

    func testSelectedWindowAllowsSingleMatchingAppWindowWithoutFocusedID() {
        let windows = [
            ScreenshotWindowCandidate(
                windowID: 10,
                bundleID: "com.example.app",
                isOnScreen: true,
                frame: nil
            ),
            ScreenshotWindowCandidate(
                windowID: 20,
                bundleID: "com.other.app",
                isOnScreen: true,
                frame: nil
            )
        ]

        let selected = ScreenshotCaptureSelection.selectedWindowID(
            activeBundleId: "com.example.app",
            activeWindowID: nil,
            windowCandidates: windows
        )

        XCTAssertEqual(selected, 10)
    }
}
