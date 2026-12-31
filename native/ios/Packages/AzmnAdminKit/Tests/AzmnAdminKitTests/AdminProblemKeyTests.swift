import XCTest
@testable import AzmnAdminKit

/// CODE-ADMIN-01: the refusal body is kept under the middleware's operation id and read back through the generated
/// response type's name. These two spellings are what the two sides actually produce.
final class AdminProblemKeyTests: XCTestCase {

    func testTheGeneratedTypeNameMatchesTheDocumentOperationId() {
        XCTAssertEqual(
            AdminProblemKey.normalized("AdminListAlerts"),
            AdminProblemKey.normalized("adminListAlerts")
        )
    }

    func testTheLoginOperationKeepsItsOwnKey() {
        // AdminAuthCalls passes the document id itself for login, because its 422 carries `fieldErrors.captcha`.
        XCTAssertEqual(AdminProblemKey.normalized("adminLogin"), "adminlogin")
        XCTAssertEqual(AdminProblemKey.normalized("AdminLogin"), "adminlogin")
    }

    func testTwoDifferentOperationsStayDifferent() {
        XCTAssertNotEqual(
            AdminProblemKey.normalized("adminRevokeUserSessions"),
            AdminProblemKey.normalized("adminRevokeMyOtherSessions")
        )
    }
}
