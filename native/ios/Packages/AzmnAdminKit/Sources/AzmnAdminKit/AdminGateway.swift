import Foundation

/// Everything the admin app can do, one method per operation it uses. The live implementation over AzmnAPIAdmin lives in
/// Apps/AzmnAdmin (the generated client is an app concern, as it is on Android); the tests implement this with a script.
public protocol AdminGateway: Sendable {
    func me() async throws -> AdminProfile

    /// The terms or the privacy policy. Public on the server, so it answers before an admin signs in.
    func legalDocument(slug: String) async throws -> AdminLegalDocument

    func dashboard(range: String) async throws -> Dashboard
    func monitor(specId: String, tab: String, query: String, page: Int) async throws -> MonitorPage
    func detail(kind: String, id: String) async throws -> AdminDetail

    func assignees() async throws -> [Assignee]
    func assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String) async throws
    func addDisputeNote(disputeId: String, body: String, idempotencyKey: String) async throws
    func replySupportTicket(ticketId: String, body: String, idempotencyKey: String) async throws

    func safetyReports(status: String?) async throws -> SafetyPage

    /// SAFE-DEALS: the deals waiting for their payout, with the commission exactly as it was frozen on each deal.
    func dealReleaseQueue() async throws -> DealReleaseQueue
    func dealReports(status: String?, type: String?) async throws -> [DealReportRow]
    func reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String) async throws

    /// SAFE-DEALS settings: the six keys with the bounds the server enforces, and one change with its written reason.
    func safeDealsSettings() async throws -> [SafeDealsSetting]
    func updateSafeDealsSetting(key: String, intValue: Int?, enumValue: String?, reason: String,
                                idempotencyKey: String) async throws -> SafeDealsSetting
    func startSafetyReview(reportId: String, idempotencyKey: String) async throws
    func decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String) async throws

    func revokeUserSessions(userId: String, reason: String, idempotencyKey: String) async throws -> Int
    func revokeMyOtherSessions(idempotencyKey: String) async throws -> Int
    func mySessions() async throws -> [AdminDeviceSession]
    func revokeMySession(sessionId: String, idempotencyKey: String) async throws

    func classifiedQueue(status: String?) async throws -> ClassifiedPage
    func decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String) async throws

    func stepUp(code: String) async throws
}

/// The session operations the gate needs, as the kit sees them. The app implements it over AzmnSessionKit's SessionManager
/// so this package keeps no dependency on the session storage or the generated client.
public protocol AdminSessionPort: AnyObject, Sendable {
    var installationId: String { get }
    /// [captchaToken] is the answer to a login captcha (SEC-194), or nil when the screen had none to solve.
    func signIn(identifier: String, password: String, appVersion: String, captchaToken: String?) async throws
    /// The answer says whether the server confirmed the logout (FIX-SIGNOUT-01).
    func signOut() async -> Bool
}

public extension AdminSessionPort {
    /// The sign-in every screen that knows nothing about a captcha makes.
    func signIn(identifier: String, password: String, appVersion: String) async throws {
        try await signIn(identifier: identifier, password: password, appVersion: appVersion, captchaToken: nil)
    }
}

/// The auth calls beyond the session port: whether the account already has an authenticator, the enrolment secret, and the
/// TOTP check. The app implements it over the generated admin client.
public protocol AdminAuthFlow: Sendable {
    var lastMfaEnrolled: Bool { get }
    func enrollTotp() async throws -> String
    func verifyTotp(code: String) async throws
}
