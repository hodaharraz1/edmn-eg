import XCTest
@testable import AzmnAdminKit

/// Parity: the same cases the Android admin module asserts (AdminFormatTest, AdminStatusTest, MonitorSpecsTest,
/// AdminModelTest). The Flutter source of truth is apps/admin_mobile/test/admin_app_test.dart.
final class AdminFormatTests: XCTestCase {
    private let suffix = String(String.UnicodeScalarView([0x62C, 0x2E, 0x645].map { UnicodeScalar($0)! }))

    func testWholePoundHasNoDecimals() {
        XCTAssertEqual("1,000 \(suffix)", AdminFormat.egp(100_000))
    }

    func testTenthOfAPoundHasOneDecimal() {
        XCTAssertEqual("12.5 \(suffix)", AdminFormat.egp(1_250))
    }

    func testPiastresHaveTwoDecimals() {
        XCTAssertEqual("123.45 \(suffix)", AdminFormat.egp(12_345))
    }

    func testNegativeKeepsItsSign() {
        XCTAssertEqual("-1.5 \(suffix)", AdminFormat.egp(-150))
    }

    func testNoAmountIsTheDash() {
        XCTAssertEqual(String(UnicodeScalar(0x2014)!), AdminFormat.egp(nil))
    }

    func testEnglishPutsTheCodeFirst() {
        XCTAssertEqual("EGP 1,000", AdminFormat.egp(100_000, languageCode: "en"))
    }
}

final class AdminStatusTests: XCTestCase {
    func testKnownStatusesKeepTheirLabelAndTone() {
        XCTAssertEqual(AdminLabel("adminStatusApproved"), adminStatus("APPROVED").label)
        XCTAssertEqual(.success, adminStatus("APPROVED").tone)
        XCTAssertEqual(.danger, adminStatus("OPEN").tone)
        XCTAssertEqual(.neutral, adminStatus("CLOSED").tone)
    }

    func testUnknownCodeIsNeutralAndHasNoLabel() {
        XCTAssertNil(adminStatus("SOMETHING_NEW").label)
        XCTAssertEqual(.neutral, adminStatus("SOMETHING_NEW").tone)
    }

    func testSafetyReasonsHaveTheirOwnKeys() {
        XCTAssertEqual(AdminLabel("adminSafetyReasonSCAM"), safetyReasonLabel("SCAM"))
        XCTAssertEqual(AdminLabel("adminSafetyReasonPROHIBITED"), safetyReasonLabel("PROHIBITED_ITEM"))
        XCTAssertNil(safetyReasonLabel("OTHER_REASON"))
    }
}

final class MonitorSpecsTests: XCTestCase {
    func testTableCarriesEveryQueue() {
        XCTAssertEqual(
            ["coupons", "flash-deals", "sellers", "identity", "orders", "deals", "disputes",
             "closures", "audit", "returns", "cod", "customers", "support", "alerts"],
            monitorSpecs.map(\.id)
        )
    }

    func testPermissionOrSecondPermissionOpensAScreen() {
        let closures = monitorSpec("closures")
        XCTAssertEqual(true, closures?.allowedFor(["customers.view"]))
        XCTAssertEqual(true, closures?.allowedFor(["customers.manage"]))
        XCTAssertEqual(false, closures?.allowedFor(["orders.view"]))
    }

    func testAuditActorTabsKeepTheServerWords() {
        XCTAssertEqual(["ADMIN", "SELLER", "CUSTOMER", "SYSTEM"],
                       monitorSpec("audit")?.tabs.compactMap(\.literal) ?? [])
    }

    func testUnknownIdIsNotAScreen() {
        XCTAssertNil(monitorSpec("nope"))
    }
}

private final class FakeSession: AdminSessionPort, @unchecked Sendable {
    var installationId: String { "installation-0000000001" }
    var signedIn = 0
    var signedOut = 0
    var captchaToken: String?
    func signIn(identifier: String, password: String, appVersion: String, captchaToken: String?) async throws {
        signedIn += 1
        self.captchaToken = captchaToken
    }
    /// FIX-SIGNOUT-01: the port reports whether the server confirmed; the fake says yes unless a test asks otherwise.
    var signOutConfirmed = true
    func signOut() async -> Bool { signedOut += 1; return signOutConfirmed }
}

private struct FakeAuth: AdminAuthFlow {
    let lastMfaEnrolled: Bool
    let secret: String
    let codeAccepted: Bool

    func enrollTotp() async throws -> String { secret }
    func verifyTotp(code: String) async throws {
        if !codeAccepted { throw AdminFailure("validation") }
    }
}

private final class FakeGateway: AdminGateway, @unchecked Sendable {
    var calls: [String] = []
    let profile: AdminProfile

    init(profile: AdminProfile) { self.profile = profile }

    func me() async throws -> AdminProfile { calls.append("me"); return profile }
    func legalDocument(slug: String) async throws -> AdminLegalDocument {
        calls.append("legalDocument:\(slug)")
        return AdminLegalDocument(slug: slug, title: "Title of \(slug)", body: "Body of \(slug)", approved: true)
    }
    func dashboard(range: String) async throws -> Dashboard { throw AdminFailure("unused") }
    func monitor(specId: String, tab: String, query: String, page: Int) async throws -> MonitorPage { throw AdminFailure("unused") }
    func detail(kind: String, id: String) async throws -> AdminDetail { throw AdminFailure("unused") }
    func assignees() async throws -> [Assignee] { [] }
    func assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String) async throws {}
    func addDisputeNote(disputeId: String, body: String, idempotencyKey: String) async throws {}
    func replySupportTicket(ticketId: String, body: String, idempotencyKey: String) async throws {}
    func safetyReports(status: String?) async throws -> SafetyPage { SafetyPage(rows: [], counts: [:]) }
    func startSafetyReview(reportId: String, idempotencyKey: String) async throws {}
    func decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String) async throws {}
    func revokeUserSessions(userId: String, reason: String, idempotencyKey: String) async throws -> Int { 0 }
    func revokeMyOtherSessions(idempotencyKey: String) async throws -> Int { 0 }
    func mySessions() async throws -> [AdminDeviceSession] { [] }
    func revokeMySession(sessionId: String, idempotencyKey: String) async throws {}
    func dealReleaseQueue() async throws -> DealReleaseQueue { DealReleaseQueue(kycThreshold: 0, items: []) }
    func dealReports(status: String?, type: String?) async throws -> [DealReportRow] { [] }
    func reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String) async throws {}
    func safeDealsSettings() async throws -> [SafeDealsSetting] { [] }
    func updateSafeDealsSetting(key: String, intValue: Int?, enumValue: String?, reason: String,
                                idempotencyKey: String) async throws -> SafeDealsSetting {
        SafeDealsSetting(key: key, kind: "int", intValue: intValue, enumValue: enumValue, min: nil, max: nil, options: [])
    }
    func classifiedQueue(status: String?) async throws -> ClassifiedPage { ClassifiedPage(rows: [], pending: nil) }
    func decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String) async throws {}
    func stepUp(code: String) async throws {}
}

/// The config call, scripted: the next answer, or nil for a failed read.
private final class FakeConfig: AdminConfigSource, @unchecked Sendable {
    var next: AdminAppConfig?

    init(next: AdminAppConfig?) { self.next = next }

    func load() async -> AdminAppConfig? { next }
}

/// Main actor, because `AdminModel` is: the model's state belongs to the screens, and the tests read it the same way.
@MainActor
final class AdminModelTests: XCTestCase {
    private func model(enrolled: Bool = true, codeAccepted: Bool = true,
                       permissions: [String] = ["orders.view"]) -> (AdminModel, FakeGateway, FakeSession) {
        let gateway = FakeGateway(profile: AdminProfile(id: "user-1", fullName: "Mona Admin",
                                                        email: "mona@edmn.local", permissions: permissions))
        let session = FakeSession()
        let auth = FakeAuth(lastMfaEnrolled: enrolled, secret: "JBSWY3DPEHPK3PXP", codeAccepted: codeAccepted)
        return (AdminModel(session: session, gateway: gateway, auth: auth, appVersion: "1.0.0"), gateway, session)
    }

    func testTheModelReadsTheConfigAndKeepsItsLastGoodAnswer() async {
        let source = FakeConfig(next: AdminAppConfig(minAdminVersion: "9.0.0", maintenanceMode: false))
        let gateway = FakeGateway(profile: AdminProfile(id: "user-1", fullName: "Mona Admin",
                                                        email: "mona@edmn.local", permissions: ["orders.view"]))
        let auth = FakeAuth(lastMfaEnrolled: true, secret: "JBSWY3DPEHPK3PXP", codeAccepted: true)
        let model = AdminModel(session: FakeSession(), gateway: gateway, auth: auth, appVersion: "1.0.0",
                               configSource: source)

        XCTAssertEqual(AdminBlock.none, model.block)
        await model.loadAppConfig()
        XCTAssertEqual(AdminBlock.updateRequired, model.block)

        source.next = nil
        await model.loadAppConfig()
        XCTAssertEqual(AdminBlock.updateRequired, model.block)
    }

    func testSigningInAsksForTheCodeBeforeAnyScreen() async {
        let (model, gateway, session) = model()
        await model.signIn(identifier: "mona@edmn.local", password: "pw")
        XCTAssertEqual(.needsMfa, model.phase)
        XCTAssertEqual(1, session.signedIn)
        XCTAssertNil(model.profile)
        XCTAssertTrue(gateway.calls.isEmpty)
    }

    func testVerifiedCodeOpensTheApp() async {
        let (model, gateway, _) = model()
        await model.signIn(identifier: "mona@edmn.local", password: "pw")
        await model.verify(code: "123456")
        XCTAssertEqual(.ready, model.phase)
        XCTAssertEqual("Mona Admin", model.profile?.fullName)
        XCTAssertEqual(["me"], gateway.calls)
    }

    func testAccountWithoutAuthenticatorSeesTheSecret() async {
        let (model, _, _) = model(enrolled: false)
        await model.signIn(identifier: "mona@edmn.local", password: "pw")
        XCTAssertEqual(.needsMfa, model.phase)
        XCTAssertEqual("JBSWY3DPEHPK3PXP", model.totpSecret)
    }

    func testWrongCodeStaysOnTheGate() async {
        let (model, _, _) = model(codeAccepted: false)
        await model.signIn(identifier: "mona@edmn.local", password: "pw")
        await model.verify(code: "000000")
        XCTAssertEqual(.needsMfa, model.phase)
        XCTAssertEqual("validation", model.failure?.code)
    }

    func testUnauthenticatedEndsTheSessionAndGoesHome() async {
        let (model, _, _) = model()
        await model.signIn(identifier: "mona@edmn.local", password: "pw")
        await model.verify(code: "123456")
        model.push(.dashboard)
        model.onRefusal(AdminFailure("unauthenticated"))
        XCTAssertEqual(.signedOut, model.phase)
        XCTAssertEqual(.home, model.route)
        XCTAssertFalse(model.pop())
    }

    func testBackWalksTheStack() async {
        let (model, _, _) = model()
        await model.signIn(identifier: "mona@edmn.local", password: "pw")
        await model.verify(code: "123456")
        model.push(.monitor("orders"))
        model.push(.detail(kind: "orders", id: "row-1"))
        XCTAssertEqual(.detail(kind: "orders", id: "row-1"), model.route)
        XCTAssertTrue(model.pop())
        XCTAssertEqual(.monitor("orders"), model.route)
        XCTAssertTrue(model.pop())
        XCTAssertEqual(.home, model.route)
        XCTAssertFalse(model.pop())
    }

    func testAWriteKeepsItsKeyAfterANetworkFailureAndRenewsAfterAFinalAnswer() async {
        let (model, _, _) = model()
        var sent: [String] = []
        do {
            _ = try await model.write("note:d1") { key in
                sent.append(key)
                throw AdminFailure("network", transient: true)
            }
        } catch {}
        do {
            _ = try await model.write("note:d1") { key in
                sent.append(key)
                throw AdminFailure("conflict")
            }
        } catch {}
        _ = try? await model.write("note:d1") { key in sent.append(key) }
        _ = try? await model.write("note:d1") { key in sent.append(key) }
        XCTAssertEqual(4, sent.count)
        XCTAssertEqual(sent[0], sent[1])
        XCTAssertNotEqual(sent[1], sent[2])
        XCTAssertNotEqual(sent[2], sent[3])
    }

}

/// The rule the admin screens follow: one key per intent, kept across a network failure and retired on a final answer.
/// The Android twin is `IdempotencyTest` in `app/admin`.
final class AdminIdempotencyTests: XCTestCase {
    func testAnIntentKeepsItsKeyUntilItIsSettled() {
        var keys = AdminIdempotency()
        let first = keys.key(for: "safety.start:r1")
        XCTAssertEqual(first, keys.key(for: "safety.start:r1"))
        keys.settle("safety.start:r1")
        XCTAssertNotEqual(first, keys.key(for: "safety.start:r1"))
    }

    func testDifferentIntentsGetDifferentKeys() {
        var keys = AdminIdempotency()
        let minted = [
            keys.key(for: "safety.start:r1"),
            keys.key(for: "safety.start:r2"),
            keys.key(for: "dispute.note:d1:a"),
            keys.key(for: "dispute.note:d1:b"),
        ]
        XCTAssertEqual(4, Set(minted).count)
        XCTAssertEqual(4, keys.pendingIntents)
    }

    func testOnlyAFinalAnswerRetiresTheKey() {
        var keys = AdminIdempotency()
        _ = keys.key(for: "support.reply:t1:hello")
        keys.settle("support.reply:t1:hello", failure: AdminFailure("network", transient: true))
        XCTAssertEqual(1, keys.pendingIntents)
        keys.settle("support.reply:t1:hello", failure: AdminFailure("invalid_state"))
        XCTAssertEqual(0, keys.pendingIntents)
    }

    func testSuccessRetiresTheKey() {
        var keys = AdminIdempotency()
        _ = keys.key(for: "sessions.revoke:s1")
        keys.settle("sessions.revoke:s1", failure: nil)
        XCTAssertEqual(0, keys.pendingIntents)
    }
}

/// The legal screen sits above the gate: it opens before sign-in, because the terms are public, and closes back to it.
///
/// Main actor, for the same reason `AdminModelTests` is: `AdminModel` is main-actor isolated, so a nonisolated async test
/// cannot call its synchronous `showLegal`/`hideLegal` or read `legalVisible` at all.
@MainActor
final class AdminLegalModelTests: XCTestCase {
    func testTheLegalScreenOpensBeforeSignInAndClosesBackToTheGate() async {
        let gateway = FakeGateway(profile: AdminProfile(id: "user-1", fullName: "Mona Admin",
                                                        email: "mona@edmn.local", permissions: []))
        let auth = FakeAuth(lastMfaEnrolled: true, secret: "JBSWY3DPEHPK3PXP", codeAccepted: true)
        let model = AdminModel(session: FakeSession(), gateway: gateway, auth: auth, appVersion: "1.0.0")

        XCTAssertFalse(model.legalVisible)
        model.showLegal()
        XCTAssertTrue(model.legalVisible)
        // Still signed out: the terms are public, so opening them is not a way into the app.
        XCTAssertEqual(AdminPhase.signedOut, model.phase)
        XCTAssertTrue(gateway.calls.isEmpty)

        model.hideLegal()
        XCTAssertFalse(model.legalVisible)
    }
}
