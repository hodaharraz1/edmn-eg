import XCTest
@testable import AzmnCore

/// The digits a number field reads: the same five cases the Android `LatinDigitsTest` pins, so the two platforms cannot
/// drift apart on what counts as a number.
final class AzmnDigitsTests: XCTestCase {
    func testArabicIndicDigitsBecomeWestern() {
        XCTAssertEqual(AzmnDigits.latin("\u{0665}\u{0660}\u{0660}"), "500")
    }

    func testPersianDigitsBecomeWestern() {
        XCTAssertEqual(
            AzmnDigits.latin("\u{06F1}\u{06F2}\u{06F3}\u{06F4}\u{06F5}\u{06F6}\u{06F7}\u{06F8}\u{06F9}\u{06F0}"),
            "1234567890"
        )
    }

    func testArabicDecimalAndThousandsMarks() {
        XCTAssertEqual(AzmnDigits.latin("\u{0661}\u{066C}\u{0662}\u{0665}\u{0660}\u{066B}\u{0665}"), "1250.5")
    }

    func testMixedInputKeepsEverythingElseAsTyped() {
        XCTAssertEqual(AzmnDigits.latin("\u{0665}00 \u{06F1}2"), "500 12")
        XCTAssertEqual(AzmnDigits.latin("abc \u{062C}.\u{0645}"), "abc \u{062C}.\u{0645}")
    }

    func testEmptyStaysEmpty() {
        XCTAssertEqual(AzmnDigits.latin(""), "")
    }
}
