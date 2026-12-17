import XCTest
@testable import AzmnCore

/// The same six cases the Android `AzmnNumbersTest` pins: an unusable number is reported, never replaced by a default.
final class AzmnNumbersTests: XCTestCase {
    func testAnEmptyFieldIsEmptyNotZero() {
        XCTAssertEqual(AzmnNumbers.wholeNumberProblem(""), .empty)
        XCTAssertEqual(AzmnNumbers.wholeNumberProblem("   "), .empty)
        XCTAssertEqual(AzmnNumbers.amountProblem(""), .empty)
    }

    func testLettersAreNotANumber() {
        XCTAssertEqual(AzmnNumbers.wholeNumberProblem("abc"), .notANumber)
        XCTAssertEqual(AzmnNumbers.amountProblem("12.3.4"), .notANumber)
    }

    func testZeroDaysIsTooSmallAndZeroPoundsIsAllowed() {
        XCTAssertEqual(AzmnNumbers.wholeNumberProblem("0"), .tooSmall)
        XCTAssertNil(AzmnNumbers.amountProblem("0"))
        XCTAssertEqual(AzmnNumbers.amountProblem("0", allowZero: false), .tooSmall)
        XCTAssertEqual(AzmnNumbers.wholeNumberProblem("2", minimum: 3), .tooSmall)
    }

    func testADayRangeIsInvertedOnlyWhenTheLowEndPassesTheHighOne() {
        XCTAssertNil(AzmnNumbers.daysRangeProblem(min: "1", max: "3"))
        XCTAssertNil(AzmnNumbers.daysRangeProblem(min: "3", max: "3"))
        XCTAssertEqual(AzmnNumbers.daysRangeProblem(min: "4", max: "3"), .rangeInverted)
        XCTAssertEqual(AzmnNumbers.daysRangeProblem(min: "", max: "3"), .empty)
        XCTAssertEqual(AzmnNumbers.daysRangeProblem(min: "1", max: "x"), .notANumber)
    }

    func testArabicDigitsAreReadBeforeTheCheck() {
        XCTAssertNil(AzmnNumbers.wholeNumberProblem("\u{0663}"))
        XCTAssertEqual(AzmnNumbers.wholeNumberProblem("\u{0660}"), .tooSmall)
        XCTAssertNil(AzmnNumbers.daysRangeProblem(min: "\u{0661}", max: "\u{0663}"))
    }

    func testAnAmountKeepsItsDecimals() {
        XCTAssertNil(AzmnNumbers.amountProblem("12.50"))
        XCTAssertNil(AzmnNumbers.amountProblem("\u{0661}\u{0662}\u{066B}\u{0665}\u{0660}"))
        XCTAssertEqual(AzmnNumbers.amountProblem("12,50"), .notANumber)
    }
}
