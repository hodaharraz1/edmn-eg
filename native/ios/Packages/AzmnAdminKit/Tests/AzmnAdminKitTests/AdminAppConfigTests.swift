import XCTest
@testable import AzmnAdminKit

/// Parity: the same cases the Android admin module asserts (`AdminAppConfigTest`), and the same rules the Flutter app
/// applies in `apps/customer_mobile/lib/src/version.dart`.
final class AdminAppConfigTests: XCTestCase {
    private let body = """
        {"minSupportedVersion":{"customer":"1.4.0","admin":"1.2.0"},"defaultLocale":"ar","locales":["ar","en"],
         "currency":"EGP","realMoneyEnabled":false,"maintenanceMode":false,"deliveryOtp":{"inApp":true,"sms":true}}
        """

    func testReadsTheAdminMinimumAndTheSwitch() throws {
        let config = try XCTUnwrap(AdminAppConfig(json: Data(body.utf8)))
        XCTAssertEqual("1.2.0", config.minAdminVersion)
        XCTAssertFalse(config.maintenanceMode)
    }

    func testABodyWithoutTheAdminHalfNamesNoMinimum() throws {
        let json = #"{"minSupportedVersion":{"customer":"1.4.0"},"maintenanceMode":true}"#
        let config = try XCTUnwrap(AdminAppConfig(json: Data(json.utf8)))
        XCTAssertEqual("", config.minAdminVersion)
        XCTAssertTrue(config.maintenanceMode)
    }

    func testABodyThatIsNotAnAppConfigIsNoConfig() {
        XCTAssertNil(AdminAppConfig(json: Data("<html>503 Service Unavailable</html>".utf8)))
        XCTAssertNil(AdminAppConfig(json: Data()))
    }

    func testVersionComparisonFollowsTheFlutterRules() {
        XCTAssertTrue(isVersionSupported("1.2.0", minimum: "1.0.0"))
        XCTAssertFalse(isVersionSupported("1.2.0+7", minimum: "1.10.0"))
        XCTAssertTrue(isVersionSupported("1.0.0", minimum: "1.0.0"))
        XCTAssertTrue(isVersionSupported("1.0", minimum: "1.0.0"))
        XCTAssertTrue(isVersionSupported("2", minimum: "1.9.9"))
        XCTAssertFalse(isVersionSupported("", minimum: "1.0.0"))
    }

    func testAMissingConfigBlocksNothing() {
        XCTAssertEqual(AdminBlock.none, adminBlock(config: nil, currentVersion: "1.0.0"))
        let open = AdminAppConfig(minAdminVersion: "", maintenanceMode: false)
        XCTAssertEqual(AdminBlock.none, adminBlock(config: open, currentVersion: "1.0.0"))
    }

    func testAnOldBuildIsSentToTheUpdateScreen() {
        let config = AdminAppConfig(minAdminVersion: "1.2.0", maintenanceMode: false)
        XCTAssertEqual(AdminBlock.updateRequired, adminBlock(config: config, currentVersion: "1.1.9"))
        XCTAssertEqual(AdminBlock.none, adminBlock(config: config, currentVersion: "1.2.0"))
    }

    func testMaintenanceOutranksAnOldBuild() {
        let config = AdminAppConfig(minAdminVersion: "1.2.0", maintenanceMode: true)
        XCTAssertEqual(AdminBlock.maintenance, adminBlock(config: config, currentVersion: "1.1.9"))
    }
}
