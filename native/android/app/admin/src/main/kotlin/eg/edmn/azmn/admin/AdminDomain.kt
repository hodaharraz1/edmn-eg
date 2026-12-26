package eg.edmn.azmn.admin

import java.time.OffsetDateTime

/**
 * What the admin screens render, independent of the generated client.
 *
 * The generated types stop at [AdminLiveGateway]: screens read these models, and the tests build them by hand. That is
 * the same split the Flutter app has (AdminApi returns typed models, the widget tests fake the API), and it is why the
 * mapping from the wire to a screen is testable without a server.
 *
 * Money is ALWAYS integer piastres, exactly as the API sends it, and is formatted once in the UI (formatEgp).
 */
data class AdminProfile(
    val id: String,
    val fullName: String,
    val email: String?,
    val permissions: List<String>,
) {
    fun allows(permission: String?): Boolean = permission == null || permissions.contains(permission)
}

data class Kpis(
    val gmv: Int?,
    val revenue: Int?,
    val ordersPaid: Int?,
    val ordersTotal: Int?,
    val deals: Int?,
    val activeBuyers: Int?,
    val activeSellers: Int?,
    val returnRate: Double,
    val disputeRate: Double,
)

data class Queues(
    val pendingSellers: Int,
    val pendingProducts: Int,
    val pendingPayments: Int,
    val pendingWithdrawals: Int,
    val pendingWithdrawalsAmount: Int?,
    val pendingRefunds: Int,
    val openDisputes: Int,
    val openTickets: Int,
    val unconfirmedDeliveries: Int,
)

data class RankRow(val name: String, val gmv: Int?)

data class Dashboard(
    val range: String,
    val realMoney: Boolean,
    val kpis: Kpis,
    val queues: Queues,
    val topCategories: List<RankRow>,
    val topSellers: List<RankRow>,
)

/** One row of any monitoring list. `status` stays the server's code: the label and the tone are decided at render time. */
data class MonitorRow(
    val id: String,
    /** Opens `<spec.path>/<detailId>` when set (a follow-up row opens its parent order). */
    val detailId: String? = null,
    val title: String,
    /**
     * A sentence the card draws instead of [title]. An audit row's title is a server code ("deal.created") the app ships
     * a sentence for, and the gateway has no Context to resolve it.
     */
    val titleRes: Int = 0,
    /**
     * A server code this build has no sentence for. ADMIN-CODES-01: the reviewer sees the code itself, so a code the
     * server added after this build can be reported instead of showing a dead end.
     */
    val unknownCode: String? = null,
    val subtitle: String? = null,
    val status: String,
    val amount: Int? = null,
    val badge: String? = null,
    val at: OffsetDateTime? = null,
)

/**
 * A page of rows plus the page number the next "load more" asks for. Page-numbered lists pass the next number; the audit
 * log pages by keyset, so there the number is the `before` cursor the server returned. Null means the end.
 */
data class MonitorPage(val rows: List<MonitorRow>, val nextPage: Int? = null)

enum class Tone { neutral, info, success, warning, danger }

/** A label/value pair. Exactly one of [text] and [money] is set; [ltr] keeps ids, emails and tracking numbers readable. */
data class DetailField(
    val labelRes: Int = 0,
    /** A label the server sent (a checklist item, a document kind); used when [labelRes] is 0. */
    val label: String? = null,
    val text: String? = null,
    /** A value the app ships as a resource (a yes/no, a status label, a next step). */
    val valueRes: Int = 0,
    val money: Int? = null,
    val ltr: Boolean = false,
    /** A checklist tick: true/false renders as the app's yes/no, not as text. */
    val ok: Boolean? = null,
    /** A resource sentence placed before [text]: the "protected deal" badge, then " #123". */
    val prefixRes: Int = 0,
    /** A resource sentence in brackets after [text]: the assignee's name, then "(me)". */
    val suffixRes: Int = 0,
    /**
     * A server code this build has no sentence for. ADMIN-CODES-01: the reviewer sees the code itself instead of a dead
     * end, so a new server code can be reported. Rendered as "unknown code (code)" and takes the place of [valueRes].
     */
    val unknownCode: String? = null,
)

data class TimelineEntry(val status: String, val at: OffsetDateTime?, val detail: String?)

/** A message bubble (dispute messages, support replies): [internal] paints the staff-only background. */
data class DetailNote(
    val id: String,
    val header: String,
    val body: String,
    val internal: Boolean = false,
    val staff: Boolean = false,
)

data class DetailSection(
    val titleRes: Int = 0,
    val title: String? = null,
    val fields: List<DetailField> = emptyList(),
    val notes: List<DetailNote> = emptyList(),
    val timeline: List<TimelineEntry> = emptyList(),
)

/**
 * A whole detail screen, already assembled from the server's answer. The screens are one renderer, so a new entity is a
 * mapping, not a new screen: the same shape the Flutter DetailScaffold + Section + Field produce.
 */
data class AdminDetail(
    val status: String,
    val sections: List<DetailSection>,
    val noticeRes: Int?,
    /** True when the record is still open, which is what decides whether the two dispute actions are drawn. */
    val open: Boolean = false,
    /** The dispute id for the actions, when the record has them. */
    val actionId: String? = null,
)

data class Assignee(val id: String, val name: String?, val isMe: Boolean)

data class SafetyReportRow(
    val id: String,
    val targetLabel: String,
    val reason: String,
    val status: String,
    val note: String?,
    val resolutionNote: String?,
)

data class SafetyPage(val rows: List<SafetyReportRow>, val counts: Map<String, Int>) {
    fun count(status: String): Int = counts[status] ?: 0
}

data class AdminDeviceSession(
    val id: String,
    val scope: String,
    val current: Boolean,
    val createdAt: OffsetDateTime?,
    val lastSeenAt: OffsetDateTime?,
    val expiresAt: OffsetDateTime?,
    val device: String?,
)

data class ClassifiedRow(
    val id: String,
    val section: String,
    val categoryLabel: String,
    val title: String,
    val description: String,
    val pricePiastres: Int,
    val area: String,
    val governorateName: String,
    val advertiserName: String,
    val status: String,
    val rejectionReason: String?,
    val createdAt: OffsetDateTime?,
)

data class ClassifiedPage(val rows: List<ClassifiedRow>, val pending: Int?)

/**
 * One legal document as the public content endpoint returns it: the terms, or the privacy policy.
 *
 * [approved] false means the server is still serving draft wording. The screen shows the document either way and does not
 * mark it itself, because an admin who has to accept the terms is better served by the words than by a warning about them.
 */
data class AdminLegalDocument(
    val slug: String,
    val title: String,
    val body: String,
    val approved: Boolean,
)

/**
 * A refusal the UI can name, with the server's own code (`step_up_required`, `mfa_required`, `forbidden`, ...).
 *
 * [fieldErrors] is the server's per-field reasons from a `validation_failed` problem, empty on every other refusal. It is
 * the one field SEC-194 needs and the only thing this type gained for it; the twin lives in the iOS `AdminFailure`.
 */
class AdminFailure(
    val code: String?,
    message: String? = null,
    val transient: Boolean = false,
    val fieldErrors: Map<String, List<String>> = emptyMap(),
) : Exception(message) {

    /**
     * SEC-194: the server wants a CAPTCHA answer with this sign-in. It answers `validation_failed` with a `captcha` field
     * error both when the token is missing and when it did not verify, so the screen shows the challenge and retries the
     * same request once with the token. Twin of Flutter's `ApiFailure.captchaRequired`.
     */
    val captchaRequired: Boolean get() = code == "validation_failed" && fieldErrors.containsKey("captcha")
}

/**
 * Everything the admin app can do, one method per operation it uses (47 in the spec; the write half is here).
 * [AdminLiveGateway] implements it over the generated client; the tests implement it with a script of answers.
 */
/** One deal waiting for its payout: the commission exactly as it was frozen on the deal, never a pricing snapshot. */
data class DealReleaseItem(
    val dealId: String,
    val number: Int,
    val dealType: String,
    val title: String,
    val buyerPays: Int,
    val feeAmount: Int,
    val feeBps: Int,
    val feePayer: String,
    val buyerFeeAmount: Int,
    val sellerFeeAmount: Int,
    val payout: Int,
    val receiptBasis: String?,
    val entitledAt: OffsetDateTime?,
    val payeeName: String?,
    val payeeIdentity: String,
    val releaseLocked: Boolean,
    val lockReason: String?,
)

data class DealReleaseQueue(val kycThreshold: Int, val items: List<DealReleaseItem>)

data class DealReportRow(
    val id: String,
    val dealId: String,
    val number: Int,
    val dealType: String,
    val reporterName: String?,
    val reason: String,
    val note: String?,
    val status: String,
    val createdAt: OffsetDateTime?,
)

/** One SAFE-DEALS setting as the server publishes it: value, kind, and the bounds it enforces. */
data class SafeDealsSetting(
    val key: String,
    val kind: String,
    val intValue: Int?,
    val enumValue: String?,
    val min: Int?,
    val max: Int?,
    val options: List<String>,
) {
    /** What the row shows: the number, or the chosen word of the enum. */
    val displayValue: String get() = intValue?.toString() ?: enumValue ?: "—"
}

interface AdminGateway {
    suspend fun me(): AdminProfile

    /** The terms or the privacy policy. Public on the server, so it answers before an admin signs in. */
    suspend fun legalDocument(slug: String): AdminLegalDocument
    suspend fun dashboard(range: String): Dashboard
    suspend fun monitor(specId: String, tab: String, query: String, page: Int): MonitorPage
    suspend fun detail(kind: String, id: String): AdminDetail

    suspend fun assignees(): List<Assignee>
    suspend fun assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String)
    suspend fun addDisputeNote(disputeId: String, body: String, idempotencyKey: String)
    suspend fun replySupportTicket(ticketId: String, body: String, idempotencyKey: String)

    suspend fun safetyReports(status: String?): SafetyPage
    suspend fun startSafetyReview(reportId: String, idempotencyKey: String)
    suspend fun decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String)

    suspend fun revokeUserSessions(userId: String, reason: String, idempotencyKey: String): Int
    suspend fun revokeMyOtherSessions(idempotencyKey: String): Int
    suspend fun mySessions(): List<AdminDeviceSession>
    suspend fun revokeMySession(sessionId: String, idempotencyKey: String)

    suspend fun classifiedQueue(status: String?): ClassifiedPage
    suspend fun decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String)

    suspend fun stepUp(code: String)

    /// SAFE-DEALS: the release queue, the deal reports, and the one write a report has (review or close, with a reason).
    suspend fun dealReleaseQueue(): DealReleaseQueue
    suspend fun dealReports(status: String?, type: String?): List<DealReportRow>
    suspend fun reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String)

    /// SAFE-DEALS settings: the six keys with the bounds the server enforces, and one change with its written reason.
    suspend fun safeDealsSettings(): List<SafeDealsSetting>
    suspend fun updateSafeDealsSetting(
        key: String,
        intValue: Int?,
        enumValue: String?,
        reason: String,
        idempotencyKey: String,
    ): SafeDealsSetting
}

/** One key per intent: a retry after a dropped response replays instead of acting twice. */
fun newIdempotencyKey(): String = java.util.UUID.randomUUID().toString()

/**
 * The row separators, the deal arrow, the "times" sign and the "no value" dash. They are built from code points rather
 * than typed, because every file in the patch has to be ASCII, and they must stay the exact characters the Flutter rows
 * print: a middle dot between two names, an arrow between a buyer and a seller.
 */
internal val SEP: String = String(charArrayOf(Char(0xB7)))
internal val SWAP: String = String(charArrayOf(Char(0x21C4)))
internal val TIMES: String = String(charArrayOf(Char(0xD7)))
internal val NO_VALUE: String = String(charArrayOf(Char(0x2014)))
