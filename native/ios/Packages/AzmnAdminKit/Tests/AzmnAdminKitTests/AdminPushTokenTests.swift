import XCTest
@testable import AzmnAdminKit

/// The token the server stores: lowercase hex, two characters per byte, no separators.
final class AdminPushTokenTests: XCTestCase {
    func testTokenIsLowercaseHexPerByte() {
        XCTAssertEqual("00ff10", AdminPushToken.hex(Data([0x00, 0xFF, 0x10])))
    }

    func testAThirtyTwoByteTokenIsSixtyFourCharacters() {
        let token = AdminPushToken.hex(Data(repeating: 0xAB, count: 32))
        XCTAssertEqual(64, token.count)
        XCTAssertEqual(String(repeating: "ab", count: 32), token)
    }

    func testAnEmptyTokenIsEmpty() {
        XCTAssertEqual("", AdminPushToken.hex(Data()))
    }
}
