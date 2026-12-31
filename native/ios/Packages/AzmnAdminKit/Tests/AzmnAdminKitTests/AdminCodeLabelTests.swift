import XCTest
@testable import AzmnAdminKit

/// MONITOR-CODES-01: the codes the console used to print raw - an audit action, who did it, a dispute reason, a carrier.
/// Parity: the Android `AdminCodesTest` asserts the same cases against the same ARB keys.
final class AdminCodeLabelTests: XCTestCase {
    func testAuditActionsCarryTheSentenceTheAppShips() {
        XCTAssertEqual(AdminLabel("adminActionDealCreated"), adminActionLabel("deal.created"))
        XCTAssertEqual(AdminLabel("adminActionAuthLoginFailed"), adminActionLabel("auth.login_failed"))
        XCTAssertEqual(AdminLabel("adminActionShipmentCarrierStatusApplied"), adminActionLabel("shipment.carrier_status_applied"))
    }

    func testAnActionThisBuildDoesNotKnowIsTheNeutralLabel() {
        XCTAssertEqual(adminUnknownCode, adminActionLabel("future.thing"))
        XCTAssertEqual(AdminLabel("adminCodeUnknown"), adminUnknownCode)
    }

    func testAuditActorIsTranslatedAndAStatusIsNotAnActor() {
        XCTAssertEqual(AdminLabel("adminActorADMIN"), auditActorLabel("ADMIN"))
        XCTAssertEqual(AdminLabel("adminActorANONYMOUS"), auditActorLabel("ANONYMOUS"))
        XCTAssertNil(auditActorLabel("PAID"))
    }

    func testDisputeReasonsAndCarriersAreTranslated() {
        XCTAssertEqual(AdminLabel("disputeReasonNOT_RECEIVED"), disputeReasonLabel("NOT_RECEIVED"))
        XCTAssertEqual(AdminLabel("disputeReasonSELLER_UNRESPONSIVE"), disputeReasonLabel("SELLER_UNRESPONSIVE"))
        XCTAssertEqual(adminUnknownCode, disputeReasonLabel("FUTURE_REASON"))
        XCTAssertEqual(AdminLabel("carrierBosta"), carrierLabel("bosta"))
        XCTAssertEqual(adminUnknownCode, carrierLabel("future_carrier"))
    }

    func testRecordKindsChannelsAndTicketsAreTranslated() {
        XCTAssertEqual(AdminLabel("adminKindDeal"), disputeKindLabel("DEAL"))
        XCTAssertEqual(AdminLabel("adminEntitySellerOrder"), adminEntityLabel("seller_order"))
        XCTAssertEqual(AdminLabel("adminChannelADMINMOBILE"), auditChannelLabel("ADMIN_MOBILE"))
        XCTAssertEqual(AdminLabel("adminTicketTypeWITHDRAWAL"), ticketTypeLabel("WITHDRAWAL"))
        XCTAssertEqual(AdminLabel("adminPriorityURGENT"), ticketPriorityLabel("URGENT"))
        XCTAssertEqual(adminUnknownCode, adminEntityLabel("future_entity"))
    }
}
