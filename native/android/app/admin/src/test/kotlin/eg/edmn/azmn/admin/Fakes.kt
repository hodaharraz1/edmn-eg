package eg.edmn.azmn.admin

import eg.edmn.azmn.core.session.AuthGateway
import eg.edmn.azmn.core.session.AuthFailure
import eg.edmn.azmn.core.session.AzmnSession
import eg.edmn.azmn.core.session.Device
import eg.edmn.azmn.core.session.SessionStore
import eg.edmn.azmn.core.session.TokenSet

/** The session store without the Keystore: the same three calls, in memory. */
class FakeSessionStore(private val installation: String = "installation-0000000001") : SessionStore {
    private var session: AzmnSession? = null
    var writes: Int = 0
        private set

    override fun read(): AzmnSession? = session

    override fun write(session: AzmnSession) {
        this.session = session
        writes += 1
    }

    override fun clear() {
        session = null
    }

    override fun installationId(): String = installation
}

/**
 * The auth half of the admin client, scripted: whether the account already has an authenticator, the enrolment secret it
 * answers with, and whether the next TOTP check passes.
 */
class FakeAuthFlow(
    override var lastMfaEnrolled: Boolean = true,
    private val secret: String = "JBSWY3DPEHPK3PXP",
    var codeAccepted: Boolean = true,
) : AdminAuthFlow {
    var signIns: Int = 0
        private set
    var enrollments: Int = 0
        private set
    var verifications: Int = 0
        private set

    override suspend fun signIn(identifier: String, password: String, device: Device): TokenSet {
        signIns += 1
        return TokenSet(
            userId = "user-1",
            fullName = "Mona Admin",
            accessToken = "access-1",
            accessTokenExpiresAt = 9_000_000_000_000L,
            refreshToken = "refresh-1",
            sessionExpiresAt = null,
        )
    }

    override suspend fun refresh(refreshToken: String, installationId: String): TokenSet =
        throw AuthFailure("unexpected_refresh")

    override suspend fun signOut(accessToken: String) = Unit

    override suspend fun enrollTotp(): String {
        enrollments += 1
        return secret
    }

    override suspend fun verifyTotp(code: String) {
        verifications += 1
        if (!codeAccepted) throw AuthFailure("validation", "wrong code")
    }
}

/** The data half, scripted: one answer per call, and a record of the writes the screens made. */
class FakeGateway(
    private val profile: AdminProfile = AdminProfile("user-1", "Mona Admin", "mona@edmn.local", listOf("orders.view")),
) : AdminGateway {
    val calls = mutableListOf<String>()
    var failure: AdminFailure? = null

    override suspend fun me(): AdminProfile {
        calls += "me"
        failure?.let { throw it }
        return profile
    }

    override suspend fun legalDocument(slug: String): AdminLegalDocument {
        calls += "legalDocument:$slug"
        failure?.let { throw it }
        return AdminLegalDocument(slug = slug, title = "Title of $slug", body = "Body of $slug", approved = true)
    }

    override suspend fun dashboard(range: String): Dashboard {
        calls += "dashboard:$range"
        failure?.let { throw it }
        return Dashboard(
            range = range,
            realMoney = false,
            kpis = Kpis(100, 200, 3, 4, 5, 6, 7, 0.0123, 0.0045),
            queues = Queues(1, 2, 3, 4, null, 5, 6, 7, 8),
            topCategories = listOf(RankRow("Phones", 1000)),
            topSellers = listOf(RankRow("Store", 2000)),
        )
    }

    override suspend fun monitor(specId: String, tab: String, query: String, page: Int): MonitorPage {
        calls += "monitor:$specId:$tab:$query:$page"
        failure?.let { throw it }
        return MonitorPage(listOf(MonitorRow(id = "row-1", title = "#1001", status = "OPEN")), nextPage = null)
    }

    override suspend fun detail(kind: String, id: String): AdminDetail {
        calls += "detail:$kind:$id"
        failure?.let { throw it }
        return AdminDetail(status = "OPEN", sections = emptyList(), noticeRes = null)
    }

    override suspend fun assignees(): List<Assignee> {
        calls += "assignees"
        failure?.let { throw it }
        return listOf(Assignee("user-1", "Mona Admin", true))
    }

    override suspend fun assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String) {
        calls += "assignDispute:$disputeId:$assigneeId"
        failure?.let { throw it }
    }

    override suspend fun addDisputeNote(disputeId: String, body: String, idempotencyKey: String) {
        calls += "addDisputeNote:$disputeId"
        failure?.let { throw it }
    }

    override suspend fun replySupportTicket(ticketId: String, body: String, idempotencyKey: String) {
        calls += "replySupportTicket:$ticketId"
        failure?.let { throw it }
    }

    override suspend fun safetyReports(status: String?): SafetyPage {
        calls += "safetyReports:$status"
        failure?.let { throw it }
        return SafetyPage(listOf(SafetyReportRow("r1", "Listing", "SCAM", "NEW", null, null)), mapOf("NEW" to 1))
    }

    override suspend fun startSafetyReview(reportId: String, idempotencyKey: String) {
        calls += "startSafetyReview:$reportId"
        failure?.let { throw it }
    }

    override suspend fun decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String) {
        calls += "decideSafetyReport:$reportId:$decision"
        failure?.let { throw it }
    }

    override suspend fun revokeUserSessions(userId: String, reason: String, idempotencyKey: String): Int {
        calls += "revokeUserSessions:$userId"
        failure?.let { throw it }
        return 3
    }

    override suspend fun revokeMyOtherSessions(idempotencyKey: String): Int {
        calls += "revokeMyOtherSessions"
        failure?.let { throw it }
        return 1
    }

    override suspend fun mySessions(): List<AdminDeviceSession> {
        calls += "mySessions"
        failure?.let { throw it }
        return emptyList()
    }

    override suspend fun revokeMySession(sessionId: String, idempotencyKey: String) {
        calls += "revokeMySession:$sessionId"
        failure?.let { throw it }
    }

    override suspend fun classifiedQueue(status: String?): ClassifiedPage {
        calls += "classifiedQueue:$status"
        failure?.let { throw it }
        return ClassifiedPage(emptyList(), null)
    }

    override suspend fun decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String) {
        calls += "decideClassified:$listingId:$decision"
        failure?.let { throw it }
    }

    override suspend fun stepUp(code: String) {
        calls += "stepUp"
        failure?.let { throw it }
    }

    // SAFE-DEALS: empty answers and a record of each write, like the rest of this fake.
    override suspend fun dealReleaseQueue(): DealReleaseQueue {
        calls += "dealReleaseQueue"
        failure?.let { throw it }
        return DealReleaseQueue(kycThreshold = 0, items = emptyList())
    }

    override suspend fun dealReports(status: String?, type: String?): List<DealReportRow> {
        calls += "dealReports:$status:$type"
        failure?.let { throw it }
        return emptyList()
    }

    override suspend fun reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String) {
        calls += "reviewDealReport:$reportId:$action"
        failure?.let { throw it }
    }

    override suspend fun safeDealsSettings(): List<SafeDealsSetting> {
        calls += "safeDealsSettings"
        failure?.let { throw it }
        return emptyList()
    }

    override suspend fun updateSafeDealsSetting(
        key: String,
        intValue: Int?,
        enumValue: String?,
        reason: String,
        idempotencyKey: String,
    ): SafeDealsSetting {
        calls += "updateSafeDealsSetting:$key"
        failure?.let { throw it }
        return SafeDealsSetting(key, if (enumValue != null) "enum" else "int", intValue, enumValue, null, null, emptyList())
    }
}
