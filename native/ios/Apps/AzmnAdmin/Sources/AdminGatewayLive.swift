import AzmnAdminKit
import AzmnAPIAdmin
import Foundation
import OpenAPIRuntime

/**
 The live gateway: the app's one door to the admin API.

 Every method forwards to AdminCalls or AdminAuthCalls, which own the generated-client conversation. Nothing here builds a
 request, names a generated type or decides a status code - that keeps this file readable as the answer to "what does the
 app call when the operator taps this", and keeps the mapping in one place per platform (AdminLiveGateway.kt on Android).

 The gateway is a struct over an immutable Client: the bearer token and the installation header are read per call by the
 middleware, so a refresh or a sign-out takes effect on the next request without rebuilding anything here.
 */
struct AdminGatewayLive: AdminGateway {
    let calls: AdminCalls
    let auth: AdminAuthCalls
    let legal: AdminLegalClient

    // MARK: - Identity

    func me() async throws -> AdminProfile {
        try await auth.me()
    }

    func stepUp(code: String) async throws {
        try await auth.stepUp(code: code)
    }

    // MARK: - Dashboard and the queues

    func dashboard(range: String) async throws -> Dashboard {
        try await calls.dashboard(range: range)
    }

    func monitor(specId: String, tab: String, query: String, page: Int) async throws -> MonitorPage {
        try await calls.monitor(specId: specId, tab: tab, query: query, page: page)
    }

    func detail(kind: String, id: String) async throws -> AdminDetail {
        try await calls.detail(kind: kind, id: id)
    }

    // MARK: - Disputes and support

    func assignees() async throws -> [Assignee] {
        try await calls.assignees()
    }

    func assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String) async throws {
        try await calls.assignDispute(disputeId: disputeId, assigneeId: assigneeId, idempotencyKey: idempotencyKey)
    }

    func addDisputeNote(disputeId: String, body: String, idempotencyKey: String) async throws {
        try await calls.addDisputeNote(disputeId: disputeId, body: body, idempotencyKey: idempotencyKey)
    }

    func replySupportTicket(ticketId: String, body: String, idempotencyKey: String) async throws {
        try await calls.replySupportTicket(ticketId: ticketId, body: body, idempotencyKey: idempotencyKey)
    }

    // MARK: - Safety

    func safetyReports(status: String?) async throws -> SafetyPage {
        try await calls.safetyReports(status: status)
    }

    func startSafetyReview(reportId: String, idempotencyKey: String) async throws {
        try await calls.startSafetyReview(reportId: reportId, idempotencyKey: idempotencyKey)
    }

    func decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String) async throws {
        try await calls.decideSafetyReport(reportId: reportId, decision: decision, note: note,
                                           idempotencyKey: idempotencyKey)
    }

    // MARK: - Sessions

    func revokeUserSessions(userId: String, reason: String, idempotencyKey: String) async throws -> Int {
        try await calls.revokeUserSessions(userId: userId, reason: reason, idempotencyKey: idempotencyKey)
    }

    func revokeMyOtherSessions(idempotencyKey: String) async throws -> Int {
        try await calls.revokeMyOtherSessions(idempotencyKey: idempotencyKey)
    }

    func mySessions() async throws -> [AdminDeviceSession] {
        try await calls.mySessions()
    }

    func revokeMySession(sessionId: String, idempotencyKey: String) async throws {
        try await calls.revokeMySession(sessionId: sessionId, idempotencyKey: idempotencyKey)
    }

    // MARK: - Classifieds

    // MARK: - SAFE-DEALS

    func dealReleaseQueue() async throws -> DealReleaseQueue {
        try await calls.dealReleaseQueue()
    }

    func dealReports(status: String?, type: String?) async throws -> [DealReportRow] {
        try await calls.dealReports(status: status, type: type)
    }

    func reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String) async throws {
        try await calls.reviewDealReport(reportId: reportId, action: action, note: note, idempotencyKey: idempotencyKey)
    }

    func safeDealsSettings() async throws -> [SafeDealsSetting] {
        try await calls.safeDealsSettings()
    }

    func updateSafeDealsSetting(key: String, intValue: Int?, enumValue: String?, reason: String,
                                idempotencyKey: String) async throws -> SafeDealsSetting {
        try await calls.updateSafeDealsSetting(key: key, intValue: intValue, enumValue: enumValue, reason: reason,
                                               idempotencyKey: idempotencyKey)
    }

    func classifiedQueue(status: String?) async throws -> ClassifiedPage {
        try await calls.classifiedQueue(status: status)
    }

    func decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String) async throws {
        try await calls.decideClassified(listingId: listingId, decision: decision, reason: reason,
                                         idempotencyKey: idempotencyKey)
    }

    // MARK: - Public content

    func legalDocument(slug: String) async throws -> AdminLegalDocument {
        try await legal.document(slug: slug)
    }
}
