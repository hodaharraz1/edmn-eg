import XCTest
@testable import AzmnAdminKit

final class AdminLimitsTests: XCTestCase {

    func testMfaCodeIsSixDigitsOnly() {
        XCTAssertTrue(AdminLimits.isMfaCode("123456"))
        XCTAssertFalse(AdminLimits.isMfaCode("12345"))
        XCTAssertFalse(AdminLimits.isMfaCode("1234567"))
        XCTAssertFalse(AdminLimits.isMfaCode("12345a"))
        XCTAssertFalse(AdminLimits.isMfaCode(""))
        // Arabic-Indic digits look like a code but are not what the server's ^\d{6}$ accepts.
        XCTAssertFalse(AdminLimits.isMfaCode("\u{0661}\u{0662}\u{0663}\u{0664}\u{0665}\u{0666}"))
    }

    func testLengthsAreMeasuredAfterTrimming() {
        XCTAssertTrue(AdminLimits.longEnough("abc", AdminLimits.safetyNoteMin))
        XCTAssertTrue(AdminLimits.longEnough("  abc  ", AdminLimits.safetyNoteMin))
        XCTAssertFalse(AdminLimits.longEnough("ab", AdminLimits.safetyNoteMin))
        XCTAssertFalse(AdminLimits.longEnough("   ", AdminLimits.safetyNoteMin))
        XCTAssertTrue(AdminLimits.longEnough("abc", AdminLimits.classifiedReasonMin))
        XCTAssertFalse(AdminLimits.longEnough("abc", AdminLimits.revokeReasonMin))
    }

    func testTheServerMinimumsAreTheOnesTheDocumentDeclares() {
        XCTAssertEqual(AdminLimits.safetyNoteMin, 3)
        XCTAssertEqual(AdminLimits.classifiedReasonMin, 3)
        XCTAssertEqual(AdminLimits.revokeReasonMin, 5)
        XCTAssertEqual(AdminLimits.messageMin, 2)
    }
}
