package eg.edmn.azmn.admin

import eg.edmn.azmn.admin.api.apis.AdminAccountApi
import eg.edmn.azmn.admin.api.apis.AdminActionsApi
import eg.edmn.azmn.admin.api.apis.AdminAlertsApi
import eg.edmn.azmn.admin.api.apis.AdminAuthApi
import eg.edmn.azmn.admin.api.apis.AdminCODApi
import eg.edmn.azmn.admin.api.apis.AdminClassifiedsApi
import eg.edmn.azmn.admin.api.apis.AdminCustomersApi
import eg.edmn.azmn.admin.api.apis.AdminDealsApi
import eg.edmn.azmn.admin.api.apis.AdminMonitoringApi
import eg.edmn.azmn.admin.api.apis.AdminOperationsApi
import eg.edmn.azmn.admin.api.apis.AdminReturnsApi
import eg.edmn.azmn.admin.api.apis.AdminSafetyApi
import eg.edmn.azmn.admin.api.apis.AdminSecurityApi
import eg.edmn.azmn.admin.api.apis.AdminSettingsApi
import eg.edmn.azmn.admin.api.apis.AdminSupportApi
import eg.edmn.azmn.admin.api.infrastructure.ApiResponse
import eg.edmn.azmn.admin.api.infrastructure.ClientError
import eg.edmn.azmn.admin.api.infrastructure.ServerError
import eg.edmn.azmn.admin.api.infrastructure.Success
import eg.edmn.azmn.admin.api.models.*
import eg.edmn.azmn.core.network.ProblemCodes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request
import java.time.OffsetDateTime
import java.util.UUID

/**
 * [AdminGateway] over the generated admin client - the only file that names a generated type.
 *
 * Three rules, the same ones :core:network's AzmnApi keeps:
 *  - every generated call is blocking OkHttp, so every call runs on [Dispatchers.IO]: a Compose frame never waits on a
 *    socket;
 *  - a refusal keeps the server's own problem code (`step_up_required`, `mfa_required`, `forbidden`, ...), because the
 *    screens act on the code (a step-up prompt, the MFA gate) and show the sentence in the user's language;
 *  - a 5xx is transient, so the session module keeps the session instead of signing the user out.
 *
 * The generated response bodies are read through the `*WithHttpInfo` variants: the plain ones throw a message without
 * the problem body, and the code lives in that body.
 */
class AdminLiveGateway(private val baseUrl: String, private val http: OkHttpClient) : AdminGateway, AdminPushPort {
    private val auth = AdminAuthApi(baseUrl, http)
    private val account = AdminAccountApi(baseUrl, http)
    private val alerts = AdminAlertsApi(baseUrl, http)
    private val monitoring = AdminMonitoringApi(baseUrl, http)
    private val operations = AdminOperationsApi(baseUrl, http)
    private val returns = AdminReturnsApi(baseUrl, http)
    private val cod = AdminCODApi(baseUrl, http)
    private val customers = AdminCustomersApi(baseUrl, http)
    private val support = AdminSupportApi(baseUrl, http)
    private val safety = AdminSafetyApi(baseUrl, http)
    private val deals = AdminDealsApi(baseUrl, http)
    private val settings = AdminSettingsApi(baseUrl, http)
    private val security = AdminSecurityApi(baseUrl, http)
    private val classifieds = AdminClassifiedsApi(baseUrl, http)
    private val actions = AdminActionsApi(baseUrl, http)

    // == Auth (used by the MFA gate and by the session gateway)=

    /**
     * [captchaToken] is set only on the retry that follows a `captchaRequired` refusal (SEC-194): the first attempt sends
     * nothing, exactly like the Flutter screen, so an operator is never shown a challenge the server did not ask for.
     */
    suspend fun login(
        identifier: String,
        password: String,
        installationId: String,
        appVersion: String,
        captchaToken: String? = null,
    ): SessionResult =
        call {
            auth.adminLoginWithHttpInfo(
                AdminLoginRequest(
                    identifier = identifier,
                    password = password,
                    device = DeviceInfo(
                        installationId = installationId,
                        platform = DeviceInfo.Platform.ANDROID,
                        deviceName = eg.edmn.azmn.core.network.androidDeviceName(),
                        appVersion = appVersion,
                    ),
                    captchaToken = captchaToken,
                ),
                installationId,
            )
        }

    suspend fun enrollTotp(): AdminMfaEnroll200Response = call { auth.adminMfaEnrollWithHttpInfo() }

    suspend fun verifyTotp(code: String): AdminMfaVerify200Response =
        call { auth.adminMfaVerifyWithHttpInfo(AdminMfaVerifyRequest(code = code)) }

    override suspend fun stepUp(code: String) {
        call { auth.adminStepUpWithHttpInfo(AdminMfaVerifyRequest(code = code)) }
    }

    suspend fun refresh(refreshToken: String, installationId: String): TokenPair =
        call {
            auth.adminRefreshTokenWithHttpInfo(
                AdminRefreshTokenRequest(refreshToken = refreshToken, installationId = installationId),
                installationId,
            )
        }

    suspend fun logout() {
        call { auth.adminLogoutWithHttpInfo() }
    }

    // == Read screens=

    override suspend fun me(): AdminProfile {
        val profile = call { account.adminGetMeWithHttpInfo() }
        return AdminProfile(
            id = profile.id.toString(),
            fullName = profile.fullName,
            email = profile.email,
            permissions = profile.permissions,
        )
    }

    override suspend fun dashboard(range: String): Dashboard {
        val r = call { operations.adminGetDashboardWithHttpInfo(rangeOf(range)) }
        return Dashboard(
            range = r.range.value,
            realMoney = r.realMoney,
            kpis = Kpis(
                gmv = r.kpis.gmv,
                revenue = r.kpis.revenue,
                ordersPaid = r.kpis.ordersPaid,
                ordersTotal = r.kpis.ordersTotal,
                deals = r.kpis.deals,
                activeBuyers = r.kpis.activeBuyers,
                activeSellers = r.kpis.activeSellers,
                returnRate = r.kpis.returnRate.toDouble(),
                disputeRate = r.kpis.disputeRate.toDouble(),
            ),
            queues = Queues(
                pendingSellers = r.queues.pendingSellers ?: 0,
                pendingProducts = r.queues.pendingProducts ?: 0,
                pendingPayments = r.queues.pendingPayments ?: 0,
                pendingWithdrawals = r.queues.pendingWithdrawals ?: 0,
                pendingWithdrawalsAmount = r.queues.pendingWithdrawalsAmount,
                pendingRefunds = r.queues.pendingRefunds ?: 0,
                openDisputes = r.queues.openDisputes ?: 0,
                openTickets = r.queues.openTickets ?: 0,
                unconfirmedDeliveries = r.queues.unconfirmedDeliveries ?: 0,
            ),
            topCategories = r.topCategories.map { RankRow(it.name, it.gmv) },
            topSellers = r.topSellers.map { RankRow(it.name, it.gmv) },
        )
    }

    /**
     * One loader per monitoring screen, keyed by the spec id the menu uses. The mapping is the Flutter loader's, row for
     * row: the title, the subtitle parts and which server figure is the row's amount.
     */
    override suspend fun monitor(specId: String, tab: String, query: String, page: Int): MonitorPage = when (specId) {
        "coupons" -> {
            val r = call {
                operations.adminListCouponsWithHttpInfo(
                    status = couponStatusOf(tab),
                    page = page,
                )
            }
            MonitorPage(
                rows = r.items.map { item ->
                    MonitorRow(
                        id = item.str("id") ?: "",
                        title = item.str("code") ?: "",
                        // NPAR-COUPONTYPE-01: keep the type as a token; the row renders the localized label.
                        subtitle = when (item.str("type")) {
                            "PERCENT" -> "PERCENT:${(item.num("percentBps") ?: 0) / 100}"
                            "FIXED" -> "FIXED"
                            else -> "FREE_SHIPPING"
                        },
                        status = item.str("status") ?: "",
                        amount = if (item.str("type") == "FIXED") item.num("fixedPiastres") else null,
                        at = item.date("endsAt"),
                    )
                },
                nextPage = if (page * r.pageSize < r.total) page + 1 else null,
            )
        }

        "flash-deals" -> {
            val r = call { operations.adminListFlashDealsWithHttpInfo(status = flashStatusOf(tab)) }
            MonitorPage(
                rows = r.items.map { d ->
                    MonitorRow(
                        id = d.id.toString(),
                        title = d.productTitleAr,
                        subtitle = "${d.storeName} $SEP ${d.quantitySold}/${d.quantityTotal}",
                        status = d.status,
                        amount = d.dealPricePiastres,
                        at = d.endsAt,
                    )
                },
            )
        }

        "sellers" -> {
            val r = call { monitoring.adminListSellerApplicationsWithHttpInfo(tab = sellerTabOf(tab)) }
            MonitorPage(
                rows = r.items.map { s ->
                    MonitorRow(
                        id = s.id?.toString() ?: "",
                        title = s.storeName ?: s.applicant ?: NO_VALUE,
                        subtitle = listOfNotNull(s.applicant, s.type, s.riskLevel).joinToString(" $SEP "),
                        status = s.status,
                        at = s.submittedAt,
                    )
                },
            )
        }

        "identity" -> {
            val r = call { monitoring.adminListIdentityReviewsWithHttpInfo(tab = identityTabOf(tab)) }
            MonitorPage(
                rows = r.items.map { v ->
                    MonitorRow(
                        id = v.id?.toString() ?: "",
                        title = v.name ?: NO_VALUE,
                        status = v.status,
                        badge = if (v.documentsComplete) "docs-ok" else "docs-missing",
                        at = v.submittedAt,
                    )
                },
            )
        }

        "orders" -> {
            val r = call {
                monitoring.adminListOrdersWithHttpInfo(
                    tab = if (tab == "followup") AdminMonitoringApi.TabAdminListOrders.followup else AdminMonitoringApi.TabAdminListOrders.all,
                    status = null,
                    q = query.ifBlank { null },
                    page = page,
                )
            }
            MonitorPage(
                rows = r.items.map { o ->
                    MonitorRow(
                        id = o.id?.toString() ?: "",
                        detailId = o.orderId?.toString(),
                        title = "#${o.number}",
                        subtitle = listOfNotNull(o.customer, o.store).joinToString(" $SEP "),
                        status = o.status,
                        amount = o.total,
                        at = o.at,
                    )
                },
                nextPage = if (r.hasMore) page + 1 else null,
            )
        }

        "deals" -> {
            val r = call { monitoring.adminListDealsWithHttpInfo(tab = dealsTabOf(tab)) }
            MonitorPage(
                rows = r.items.map { d ->
                    MonitorRow(
                        id = d.id?.toString() ?: "",
                        title = "#${d.number} $SEP ${d.title}",
                        subtitle = listOfNotNull(d.buyer, d.seller).joinToString(" $SWAP "),
                        status = d.status,
                        amount = d.buyerPays,
                        badge = if (d.sellerConfirmed) null else "seller-unconfirmed",
                        at = d.updatedAt,
                    )
                },
            )
        }

        "disputes" -> {
            val r = call { monitoring.adminListDisputesWithHttpInfo(tab = disputesTabOf(tab)) }
            MonitorPage(
                rows = r.items.map { d ->
                    MonitorRow(
                        id = d.id?.toString() ?: "",
                        title = "#${d.number}",
                        subtitle = listOfNotNull(d.kind, d.claimant, d.reasonCode).joinToString(" $SEP "),
                        status = d.status,
                        amount = d.claimedAmount,
                        badge = if (d.assignedToMe) "mine" else null,
                        at = d.createdAt,
                    )
                },
            )
        }

        "closures" -> {
            val r = call { monitoring.adminListClosureRequestsWithHttpInfo(tab = closuresTabOf(tab)) }
            MonitorPage(
                rows = r.items.map { c ->
                    MonitorRow(
                        id = c.id?.toString() ?: "",
                        title = c.customer ?: NO_VALUE,
                        status = c.status,
                        at = c.createdAt,
                    )
                },
            )
        }

        "audit" -> {
            val r = call {
                monitoring.adminListAuditLogWithHttpInfo(
                    action = query.ifBlank { null },
                    entityType = null,
                    actorType = auditActorOf(tab),
                    before = if (page <= 1) null else page,
                )
            }
            MonitorPage(
                rows = r.items.map { a ->
                    MonitorRow(
                        id = a.id?.toString() ?: "",
                        title = a.action,
                        // MONITOR-CODES-01: the action is a code ("deal.created"); the card draws the sentence the app
                        // ships for it, and the code itself when this build has never heard of it.
                        titleRes = adminActionLabel(a.action).takeIf { it != R.string.admin_code_unknown } ?: 0,
                        unknownCode = a.action.takeIf { adminActionLabel(it) == R.string.admin_code_unknown },
                        subtitle = listOfNotNull(a.actor ?: a.actorType, a.entityType, a.channel).joinToString(" $SEP "),
                        status = a.actorType,
                        at = a.at,
                    )
                },
                // Keyset paging: the next "before" is the server's own cursor, so a new row cannot shift the page.
                nextPage = r.nextBefore,
            )
        }

        "returns" -> {
            val r = call {
                returns.adminListReturnsWithHttpInfo(
                    tab = returnsTabOf(tab),
                    q = query.ifBlank { null },
                    page = page,
                )
            }
            MonitorPage(
                rows = r.items.map { x ->
                    MonitorRow(
                        id = x.id?.toString() ?: "",
                        title = "#${x.number}",
                        subtitle = listOfNotNull(x.store, x.customer, x.reason).joinToString(" $SEP "),
                        status = x.status,
                        amount = x.refundAmount,
                        at = x.createdAt,
                    )
                },
                nextPage = if (r.hasMore) page + 1 else null,
            )
        }

        "cod" -> {
            val r = call {
                cod.adminCodMonitorWithHttpInfo(
                    tab = if (tab == "shortfalls") AdminCODApi.TabAdminCodMonitor.shortfalls else AdminCODApi.TabAdminCodMonitor.awaiting,
                    page = page,
                )
            }
            MonitorPage(
                rows = r.items.map { x ->
                    MonitorRow(
                        id = x.id?.toString() ?: "",
                        title = x.orderNumber?.let { "#$it" } ?: "",
                        subtitle = listOfNotNull(x.customer, x.statementRef).joinToString(" $SEP "),
                        status = x.status,
                        // The server decides which figure matters: the open shortfall on that tab, the expected
                        // remittance on the other.
                        amount = if (tab == "shortfalls") x.shortfallAmount else x.expectedAmount,
                        at = x.at,
                    )
                },
                nextPage = if (r.hasMore) page + 1 else null,
            )
        }

        "customers" -> {
            val r = call { customers.adminListCustomersWithHttpInfo(q = query.ifBlank { null }, page = page) }
            MonitorPage(
                rows = r.items.map { c ->
                    MonitorRow(
                        id = c.id?.toString() ?: "",
                        title = c.name,
                        subtitle = listOfNotNull(c.email, c.phone, c.orderCount.toString()).joinToString(" $SEP "),
                        status = c.status,
                        at = c.createdAt,
                    )
                },
                nextPage = if (r.hasMore) page + 1 else null,
            )
        }

        "support" -> {
            val r = call { support.adminListSupportTicketsWithHttpInfo(tab = supportTabOf(tab), page = page) }
            MonitorPage(
                rows = r.items.map { x ->
                    MonitorRow(
                        id = x.id?.toString() ?: "",
                        title = "#${x.number} $SEP ${x.subject}",
                        subtitle = listOfNotNull(x.requester, x.type, x.priority).joinToString(" $SEP "),
                        status = x.status,
                        badge = if (x.assignedToMe) "mine" else null,
                        at = x.updatedAt,
                    )
                },
                nextPage = if (r.hasMore) page + 1 else null,
            )
        }

        "alerts" -> {
            val r = call {
                alerts.adminListAlertsWithHttpInfo(
                    stage = when (tab) {
                        "OVERDUE" -> AdminAlertsApi.StageAdminListAlerts.OVERDUE
                        "DUE" -> AdminAlertsApi.StageAdminListAlerts.DUE
                        "PRE_DEADLINE" -> AdminAlertsApi.StageAdminListAlerts.PRE_DEADLINE
                        else -> null
                    },
                    rule = null,
                    page = page,
                )
            }
            val titles = r.rules.associate { rule -> rule.code to rule.title }
            MonitorPage(
                rows = r.items.map { a ->
                    MonitorRow(
                        id = a.id.toString(),
                        title = titles[a.rule] ?: a.rule,
                        subtitle = listOfNotNull(a.ref, a.severity).joinToString(" $SEP "),
                        status = a.stage,
                        badge = if (a.sentCount > 1) "sent-${a.sentCount}" else null,
                        at = a.lastSentAt ?: a.updatedAt,
                    )
                },
                nextPage = if (r.hasMore) page + 1 else null,
            )
        }

        else -> MonitorPage(emptyList())
    }

    override suspend fun assignees(): List<Assignee> {
        val r = call { monitoring.adminListDisputeAssigneesWithHttpInfo() }
        return r.items.map { Assignee(it.id?.toString() ?: "", it.name, it.isMe) }
    }

    // == Detail screens=

    override suspend fun detail(kind: String, id: String): AdminDetail = when (kind) {
        "sellers" -> sellerDetail(call { monitoring.adminGetSellerWithHttpInfo(uuid(id)) })
        "identity" -> identityDetail(call { monitoring.adminGetIdentityReviewWithHttpInfo(uuid(id)) })
        "orders" -> orderDetail(call { monitoring.adminGetOrderWithHttpInfo(uuid(id)) })
        "deals" -> dealDetail(call { monitoring.adminGetDealWithHttpInfo(uuid(id)) })
        "disputes" -> disputeDetail(call { monitoring.adminGetDisputeWithHttpInfo(uuid(id)) })
        "returns" -> returnDetail(call { returns.adminReturnDetailWithHttpInfo(uuid(id)) })
        "customers" -> customerDetail(call { customers.adminCustomerDetailWithHttpInfo(uuid(id)) })
        "support" -> supportDetail(id, call { support.adminSupportTicketDetailWithHttpInfo(uuid(id)) })
        "coupons" -> couponDetail(call { operations.adminGetCouponUsageWithHttpInfo(uuid(id)) })
        else -> AdminDetail(status = "", sections = emptyList(), noticeRes = null)
    }

    private fun sellerDetail(s: AdminGetSeller200Response): AdminDetail = AdminDetail(
        status = s.status,
        sections = listOfNotNull(
            section(
                title = s.storeName ?: s.applicant ?: NO_VALUE,
                fields = listOfNotNull(
                    DetailField(labelRes = R.string.admin_field_type, valueRes = sellerTypeLabel(s.type)),
                    s.riskLevel?.let { DetailField(labelRes = R.string.admin_field_risk, valueRes = riskLevelLabel(it)) },
                    text(R.string.admin_field_governorate, s.governorate),
                    text(R.string.admin_field_submitted, formatTime(s.submittedAt)),
                ),
            ),
            section(
                titleRes = R.string.admin_section_checklist,
                fields = s.checklist.map { DetailField(label = it.label, ok = it.ok) },
            ),
            section(
                titleRes = R.string.admin_section_documents,
                fields = s.documents?.map { d ->
                    DetailField(
                        label = d.kind,
                        valueRes = adminStatus(d.status).first,
                        text = if (adminStatus(d.status).first == UNKNOWN_LABEL) d.status else null,
                        suffixRes = 0,
                    ).withSuffix(formatTime(d.uploadedAt))
                } ?: listOf(DetailField(labelRes = R.string.admin_docs_no_permission)),
            ),
            section(titleRes = R.string.admin_section_timeline, timeline = timeline(s.history)),
        ),
        noticeRes = R.string.admin_decisions_on_web,
    )

    private fun identityDetail(v: AdminGetIdentityReview200Response): AdminDetail = AdminDetail(
        status = v.status,
        sections = listOfNotNull(
            section(
                title = v.name ?: NO_VALUE,
                fields = listOfNotNull(
                    DetailField(
                        labelRes = R.string.admin_section_documents,
                        valueRes = if (v.documentsComplete) R.string.admin_docs_complete else R.string.admin_docs_missing,
                    ),
                    text(R.string.admin_field_submitted, formatTime(v.submittedAt)),
                    text(R.string.admin_field_reviewed, formatTime(v.reviewedAt)),
                    text(R.string.admin_field_reviewer, v.reviewedBy),
                    text(R.string.admin_field_reason, v.rejectionReason),
                ),
            ),
            section(
                titleRes = R.string.admin_section_review_trail,
                timeline = v.events.map { e ->
                    TimelineEntry(
                        status = e.to ?: e.action,
                        at = e.at,
                        detail = listOfNotNull(e.by, e.reason).filter { it.isNotEmpty() }.joinToString(" $SEP "),
                    )
                },
            ),
        ),
        noticeRes = R.string.admin_decisions_on_web,
    )

    private fun orderDetail(o: AdminGetOrder200Response): AdminDetail = AdminDetail(
        status = o.status,
        sections = buildList {
            add(
                section(
                    title = "#${o.number}",
                    fields = listOfNotNull(
                        text(R.string.admin_field_customer, o.customer),
                        text(R.string.admin_field_placed, formatTime(o.placedAt)),
                        text(R.string.admin_field_paid, formatTime(o.paidAt)),
                        money(R.string.admin_field_merchandise, o.totals.merchandise),
                        money(R.string.admin_field_shipping, o.totals.shipping),
                        money(R.string.admin_field_grand, o.totals.grand),
                        o.payment?.let { paymentField(it.method, it.status) },
                    ),
                ),
            )
            for (so in o.sellerOrders) {
                add(
                    section(
                        title = "#${so.number} $SEP ${so.store.orEmpty()}",
                        fields = buildList {
                            add(statusField(R.string.admin_field_status, so.status))
                            for (i in so.items) {
                                add(DetailField(label = "${i.title} ${TIMES} ${i.quantity ?: 0}", money = i.lineTotal))
                            }
                            val shipment = so.shipment
                            if (shipment != null) {
                                add(DetailField(labelRes = R.string.admin_section_shipment))
                                add(statusField(R.string.admin_field_status, shipment.status))
                                shipment.carrier?.takeIf { it.isNotEmpty() }?.let {
                                    add(DetailField(labelRes = R.string.admin_field_carrier, valueRes = carrierLabel(it)))
                                }
                                text(R.string.admin_field_tracking, shipment.trackingNumber, ltr = true)?.let { add(it) }
                                text(R.string.admin_field_expected, formatTime(shipment.expectedAt))?.let { add(it) }
                            }
                        },
                        timeline = so.shipment?.events?.map { e ->
                            TimelineEntry(status = e.status, at = e.at, detail = e.description)
                        }.orEmpty(),
                    ),
                )
            }
            add(section(titleRes = R.string.admin_section_timeline, timeline = timeline(o.history)))
        },
        noticeRes = R.string.admin_decisions_on_web,
    )

    private fun dealDetail(d: AdminGetDeal200Response): AdminDetail = AdminDetail(
        status = d.status,
        sections = buildList {
            add(
                section(
                    title = "${d.ref} $SEP ${d.title}",
                    fields = listOfNotNull(
                        text(R.string.admin_field_buyer, d.buyer),
                        DetailField(
                            labelRes = R.string.admin_field_seller,
                            text = d.seller ?: NO_VALUE,
                            suffixRes = if (d.sellerConfirmed) 0 else R.string.admin_seller_unconfirmed,
                        ),
                        money(R.string.admin_field_deal_total, d.money.total),
                        money(R.string.admin_field_buyer_pays, d.money.buyerPays),
                        money(R.string.admin_field_seller_gets, d.money.sellerReceives),
                        d.payment?.let { paymentField(it.method, it.status) },
                        DetailField(
                            labelRes = R.string.admin_field_hold,
                            valueRes = if (d.financialHold) R.string.admin_yes else R.string.admin_no,
                        ),
                        text(R.string.admin_field_evidence, (d.evidenceCount ?: 0).toString()),
                    ),
                ),
            )
            if (d.disputes.isNotEmpty()) {
                add(
                    section(
                        titleRes = R.string.admin_section_disputes,
                        fields = d.disputes.map { statusField(R.string.admin_field_status, it.status).withLabel("#${it.number}") },
                    ),
                )
            }
            add(section(titleRes = R.string.admin_section_timeline, timeline = timeline(d.history)))
        },
        noticeRes = R.string.admin_decisions_on_web,
    )

    private fun disputeDetail(d: AdminGetDispute200Response): AdminDetail {
        val open = d.status in setOf("OPEN", "UNDER_REVIEW", "AWAITING_INFORMATION")
        return AdminDetail(
            status = d.status,
            open = open,
            actionId = d.id?.toString(),
            sections = listOfNotNull(
                section(
                    title = "#${d.number}",
                    fields = listOfNotNull(
                        DetailField(
                            labelRes = R.string.admin_field_subject,
                            prefixRes = when (d.subject.kind.value) {
                                "DEAL" -> R.string.admin_kind_deal
                                "RETURN" -> R.string.admin_kind_return
                                else -> R.string.admin_kind_order
                            },
                            text = d.subject.number?.let { "#$it" },
                        ),
                        DetailField(
                            labelRes = R.string.admin_field_reason_code,
                            valueRes = disputeReasonLabel(d.reasonCode.orEmpty())
                                .takeIf { it != R.string.admin_code_unknown } ?: 0,
                            unknownCode = d.reasonCode?.takeIf {
                                disputeReasonLabel(it) == R.string.admin_code_unknown
                            },
                        ),
                        text(R.string.admin_field_claimant, d.claimant),
                        text(R.string.admin_field_respondent, d.respondent),
                        money(R.string.admin_field_claimed, d.claimedAmount),
                        DetailField(
                            labelRes = R.string.admin_field_assignee,
                            text = d.assignee?.name ?: if (d.assignee == null) null else NO_VALUE,
                            valueRes = if (d.assignee == null) R.string.admin_unassigned else 0,
                            suffixRes = if (d.assignee?.isMe == true) R.string.admin_me else 0,
                        ),
                        DetailField(label = d.description),
                    ),
                ),
                section(
                    titleRes = R.string.admin_section_messages,
                    notes = d.messages.map { m ->
                        DetailNote(
                            id = m.id?.toString() ?: "",
                            header = listOfNotNull(m.author ?: m.authorRole, formatTime(m.at)).joinToString(" $SEP "),
                            body = m.body,
                            internal = m.`internal`,
                        )
                    },
                ),
                section(
                    titleRes = R.string.admin_section_evidence,
                    fields = d.evidence.map { e ->
                        DetailField(label = formatTime(e.at), text = listOfNotNull(e.uploadedBy, e.note).joinToString(" $SEP "))
                    },
                ),
                section(titleRes = R.string.admin_section_timeline, timeline = timeline(d.history)),
            ),
            noticeRes = R.string.admin_decisions_on_web,
        )
    }

    private fun returnDetail(r: AdminReturnDetail200Response): AdminDetail = AdminDetail(
        status = r.status,
        sections = listOfNotNull(
            section(
                title = "#${r.number}",
                fields = listOfNotNull(
                    DetailField(labelRes = R.string.admin_field_next_step, valueRes = adminReturnNextStep(r.status)),
                    text(R.string.admin_field_reason, r.reason),
                    DetailField(
                        labelRes = R.string.admin_field_statutory,
                        valueRes = if (r.isStatutory) R.string.admin_yes else R.string.admin_no,
                    ),
                    text(R.string.admin_field_decision, r.decisionReason),
                    r.returnCarrier?.takeIf { it.isNotEmpty() }?.let {
                        DetailField(labelRes = R.string.admin_field_carrier, valueRes = carrierLabel(it))
                    },
                    text(R.string.admin_field_tracking, r.returnTracking, ltr = true),
                    text(R.string.admin_field_inspection, r.inspectionNote),
                    money(R.string.admin_field_refund, r.refundAmount),
                    text(R.string.admin_field_evidence_count, (r.evidenceCount ?: 0).toString()),
                    text(R.string.admin_field_submitted, formatTime(r.createdAt)),
                    DetailField(label = r.description),
                ),
            ),
            section(
                titleRes = R.string.admin_section_items,
                fields = r.items.map { DetailField(label = "${TIMES} ${it.quantity ?: 0}", money = it.unitPrice) },
            ),
        ),
        noticeRes = R.string.admin_returns_on_web,
    )

    private fun customerDetail(c: AdminCustomerDetail200Response): AdminDetail = AdminDetail(
        status = c.status,
        sections = listOfNotNull(
            section(
                title = c.name,
                fields = listOfNotNull(
                    c.email?.let {
                        DetailField(
                            labelRes = R.string.admin_field_email,
                            text = it,
                            ltr = true,
                            suffixRes = if (c.emailVerified) R.string.admin_verified else R.string.admin_not_verified,
                        )
                    },
                    c.phone?.let {
                        DetailField(
                            labelRes = R.string.admin_field_phone,
                            text = it,
                            ltr = true,
                            suffixRes = if (c.phoneVerified) R.string.admin_verified else R.string.admin_not_verified,
                        )
                    },
                    text(R.string.admin_field_last_login, formatTime(c.lastLoginAt)),
                    text(R.string.admin_field_joined, formatTime(c.createdAt)),
                ),
            ),
            section(
                titleRes = R.string.admin_section_activity,
                fields = listOf(
                    text(R.string.admin_count_orders, (c.counts.orders ?: 0).toString()),
                    text(R.string.admin_count_returns, (c.counts.returns ?: 0).toString()),
                    text(R.string.admin_count_disputes, (c.counts.disputes ?: 0).toString()),
                    text(R.string.admin_count_tickets, (c.counts.supportTickets ?: 0).toString()),
                    text(R.string.admin_count_deals, (c.counts.deals ?: 0).toString()),
                    text(R.string.admin_count_reviews, (c.counts.reviews ?: 0).toString()),
                ).filterNotNull(),
            ),
            if (c.addresses.isEmpty()) {
                null
            } else {
                section(
                    titleRes = R.string.admin_section_addresses,
                    fields = c.addresses.map { DetailField(label = it) },
                )
            },
            section(
                titleRes = R.string.admin_section_recent_orders,
                fields = c.recentOrders.map { o ->
                    DetailField(label = "#${o.number}", text = formatTime(o.placedAt), money = o.grandTotal, ltr = true)
                },
            ),
        ),
        noticeRes = R.string.admin_customer_manage_on_web,
    )

    private fun supportDetail(id: String, d: AdminSupportTicketDetail200Response): AdminDetail {
        val open = d.status !in setOf("RESOLVED", "CLOSED")
        return AdminDetail(
            status = d.status,
            open = open,
            actionId = d.id?.toString() ?: id,
            sections = listOfNotNull(
                section(
                    title = "#${d.number} $SEP ${d.subject}",
                    fields = listOfNotNull(
                        DetailField(labelRes = R.string.admin_field_type, valueRes = ticketTypeLabel(d.type)),
                        d.priority?.let { DetailField(labelRes = R.string.admin_field_priority, valueRes = ticketPriorityLabel(it)) },
                        if (d.fromSeller) {
                            DetailField(labelRes = R.string.admin_field_customer, valueRes = R.string.admin_from_seller)
                        } else {
                            null
                        },
                        if (d.assignedToMe) {
                            DetailField(labelRes = R.string.admin_field_assignee, valueRes = R.string.admin_me)
                        } else {
                            null
                        },
                    ),
                ),
                section(
                    titleRes = R.string.admin_section_messages,
                    notes = d.messages.map { m ->
                        DetailNote(
                            id = m.id?.toString() ?: "",
                            header = listOfNotNull(m.author ?: NO_VALUE, formatTime(m.createdAt)).joinToString(" $SEP "),
                            body = m.body,
                            internal = m.isInternal,
                            staff = m.isStaff,
                        )
                    },
                ),
            ),
            noticeRes = R.string.admin_support_on_web,
        )
    }

    private fun couponDetail(u: AdminCouponUsageResponse): AdminDetail {
        val coupon = u.coupon
        val applied = u.applied.discountPiastres
        val reserved = u.reserved.discountPiastres
        return AdminDetail(
            status = coupon.str("status") ?: "",
            sections = listOfNotNull(
                section(
                    titleRes = R.string.admin_usage_report,
                    fields = listOfNotNull(
                        text(R.string.coupon_code, coupon.str("code")),
                        coupon.str("status")?.let { statusField(R.string.admin_field_status, it) },
                        DetailField(labelRes = R.string.admin_applied_count, text = u.applied.count.toString(), money = applied),
                        DetailField(labelRes = R.string.admin_reserved_count, text = u.reserved.count.toString(), money = reserved),
                        DetailField(labelRes = R.string.admin_released_count, text = u.released.count.toString()),
                        money(R.string.admin_discount_cost, applied + reserved),
                        if (u.budgetCapPiastres == null) {
                            DetailField(labelRes = R.string.admin_budget_cap, valueRes = R.string.admin_no_budget_cap)
                        } else {
                            money(R.string.admin_budget_remaining, u.remainingBudgetPiastres)
                        },
                    ),
                ),
            ),
            noticeRes = R.string.admin_promotions_readonly_note,
        )
    }

    // == Writes (the only staff actions on mobile)=

    override suspend fun assignDispute(disputeId: String, assigneeId: String, idempotencyKey: String) {
        call {
            actions.adminAssignDisputeWithHttpInfo(
                uuid(disputeId),
                idempotencyKey,
                AdminAssignDisputeRequest(assigneeId = uuid(assigneeId)),
            )
        }
    }

    override suspend fun addDisputeNote(disputeId: String, body: String, idempotencyKey: String) {
        call {
            actions.adminAddDisputeNoteWithHttpInfo(
                uuid(disputeId),
                idempotencyKey,
                AdminAddDisputeNoteRequest(body = body),
            )
        }
    }

    override suspend fun replySupportTicket(ticketId: String, body: String, idempotencyKey: String) {
        // The reply body is the same shape as a dispute note ({body}), so the generator shares one model.
        call {
            actions.adminReplySupportTicketWithHttpInfo(
                uuid(ticketId),
                idempotencyKey,
                AdminAddDisputeNoteRequest(body = body),
            )
        }
    }

    override suspend fun safetyReports(status: String?): SafetyPage {
        val r = call { safety.adminListSafetyReportsWithHttpInfo(status = safetyStatusOf(status)) }
        return SafetyPage(
            rows = r.items.map { x ->
                SafetyReportRow(
                    id = x.id?.toString() ?: "",
                    targetLabel = x.targetLabel,
                    reason = x.reason.value,
                    status = x.status.value,
                    note = x.note,
                    resolutionNote = x.resolutionNote,
                )
            },
            counts = mapOf(
                "NEW" to (r.counts.NEW ?: 0),
                "UNDER_REVIEW" to (r.counts.UNDER_REVIEW ?: 0),
                "REMOVED" to (r.counts.REMOVED ?: 0),
                "REJECTED" to (r.counts.REJECTED ?: 0),
            ),
        )
    }

    override suspend fun startSafetyReview(reportId: String, idempotencyKey: String) {
        call { safety.adminStartSafetyReviewWithHttpInfo(uuid(reportId), idempotencyKey) }
    }

    override suspend fun decideSafetyReport(reportId: String, decision: String, note: String, idempotencyKey: String) {
        call {
            safety.adminDecideSafetyReportWithHttpInfo(
                uuid(reportId),
                idempotencyKey,
                AdminDecideSafetyReportRequest(
                    decision = if (decision == "REMOVED") {
                        AdminDecideSafetyReportRequest.Decision.REMOVED
                    } else {
                        AdminDecideSafetyReportRequest.Decision.REJECTED
                    },
                    note = note,
                ),
            )
        }
    }

    override suspend fun revokeUserSessions(userId: String, reason: String, idempotencyKey: String): Int =
        call {
            security.adminRevokeUserSessionsWithHttpInfo(
                uuid(userId),
                idempotencyKey,
                AdminRevokeUserSessionsRequest(reason = reason),
            )
        }.revoked ?: 0

    override suspend fun revokeMyOtherSessions(idempotencyKey: String): Int =
        call { account.adminRevokeMyOtherSessionsWithHttpInfo(idempotencyKey) }.revoked ?: 0

    override suspend fun mySessions(): List<AdminDeviceSession> {
        val r = call { account.adminListMySessionsWithHttpInfo() }
        return r.items.map { s ->
            AdminDeviceSession(
                id = s.id,
                scope = s.scope.value,
                current = s.current,
                createdAt = s.createdAt,
                lastSeenAt = s.lastSeenAt,
                expiresAt = s.expiresAt,
                device = s.device?.let { d -> listOfNotNull(d.app, d.platform, d.name).joinToString(" $SEP ") },
            )
        }
    }

    override suspend fun revokeMySession(sessionId: String, idempotencyKey: String) {
        call { account.adminRevokeMySessionWithHttpInfo(sessionId, idempotencyKey) }
    }

    override suspend fun classifiedQueue(status: String?): ClassifiedPage {
        val r = call { classifieds.adminClassifiedQueueWithHttpInfo(status = classifiedStatusOf(status)) }
        return ClassifiedPage(
            rows = r.items.map { x ->
                ClassifiedRow(
                    id = x.id?.toString() ?: "",
                    section = x.section.value,
                    categoryLabel = x.categoryLabel,
                    title = x.title,
                    description = x.description,
                    pricePiastres = x.pricePiasters,
                    area = x.area,
                    governorateName = x.governorateName,
                    advertiserName = x.advertiserName,
                    status = x.status,
                    rejectionReason = x.rejectionReason,
                    createdAt = x.createdAt,
                )
            },
            pending = r.pending,
        )
    }

    override suspend fun decideClassified(listingId: String, decision: String, reason: String?, idempotencyKey: String) {
        call {
            classifieds.adminDecideClassifiedWithHttpInfo(
                uuid(listingId),
                idempotencyKey,
                AdminDecideClassifiedRequest(
                    decision = if (decision == "PUBLISH") {
                        AdminDecideClassifiedRequest.Decision.PUBLISH
                    } else {
                        AdminDecideClassifiedRequest.Decision.REJECT
                    },
                    reason = reason,
                ),
            )
        }
    }

    // == Plumbing=

    private fun section(
        titleRes: Int = 0,
        title: String? = null,
        fields: List<DetailField> = emptyList(),
        notes: List<DetailNote> = emptyList(),
        timeline: List<TimelineEntry> = emptyList(),
    ): DetailSection = DetailSection(titleRes = titleRes, title = title, fields = fields, notes = notes, timeline = timeline)

    private fun text(labelRes: Int, value: String?, ltr: Boolean = false): DetailField? =
        if (value.isNullOrEmpty()) null else DetailField(labelRes = labelRes, text = value, ltr = ltr)

    private fun money(labelRes: Int, value: Int?): DetailField? =
        if (value == null) null else DetailField(labelRes = labelRes, money = value)

    private fun statusField(labelRes: Int, code: String): DetailField {
        val res = adminStatus(code).first
        return if (res == UNKNOWN_LABEL) {
            DetailField(labelRes = labelRes, text = code)
        } else {
            DetailField(labelRes = labelRes, valueRes = res)
        }
    }

    private fun paymentField(method: String, status: String): DetailField {
        val res = adminStatus(status).first
        return if (res == UNKNOWN_LABEL) {
            DetailField(labelRes = R.string.admin_field_payment, text = "$method $SEP $status")
        } else {
            DetailField(labelRes = R.string.admin_field_payment, text = method, suffixRes = res)
        }
    }

    private fun timeline(history: List<AdminGetDeal200ResponseHistoryInner>): List<TimelineEntry> =
        history.map { h ->
            TimelineEntry(
                status = h.to,
                at = h.at,
                detail = listOfNotNull(h.actor, h.note).filter { it.isNotEmpty() }.joinToString(" $SEP "),
            )
        }

    private fun uuid(value: String): UUID = UUID.fromString(value)

    private fun rangeOf(range: String): AdminOperationsApi.RangeAdminGetDashboard = when (range) {
        "today" -> AdminOperationsApi.RangeAdminGetDashboard.today
        "7d" -> AdminOperationsApi.RangeAdminGetDashboard._7d
        "90d" -> AdminOperationsApi.RangeAdminGetDashboard._90d
        "365d" -> AdminOperationsApi.RangeAdminGetDashboard._365d
        else -> AdminOperationsApi.RangeAdminGetDashboard._30d
    }

    private fun couponStatusOf(tab: String): AdminOperationsApi.StatusAdminListCoupons? = when (tab) {
        "ACTIVE" -> AdminOperationsApi.StatusAdminListCoupons.ACTIVE
        "PENDING_APPROVAL" -> AdminOperationsApi.StatusAdminListCoupons.PENDING_APPROVAL
        "PAUSED" -> AdminOperationsApi.StatusAdminListCoupons.PAUSED
        "EXPIRED" -> AdminOperationsApi.StatusAdminListCoupons.EXPIRED
        "DRAFT" -> AdminOperationsApi.StatusAdminListCoupons.DRAFT
        else -> null
    }

    private fun flashStatusOf(tab: String): AdminOperationsApi.StatusAdminListFlashDeals = when (tab) {
        "ACTIVE" -> AdminOperationsApi.StatusAdminListFlashDeals.ACTIVE
        "ENDED" -> AdminOperationsApi.StatusAdminListFlashDeals.ENDED
        "REJECTED" -> AdminOperationsApi.StatusAdminListFlashDeals.REJECTED
        "CANCELLED" -> AdminOperationsApi.StatusAdminListFlashDeals.CANCELLED
        else -> AdminOperationsApi.StatusAdminListFlashDeals.PENDING_APPROVAL
    }

    private fun sellerTabOf(tab: String): AdminMonitoringApi.TabAdminListSellerApplications =
        if (tab == "info") {
            AdminMonitoringApi.TabAdminListSellerApplications.info
        } else {
            AdminMonitoringApi.TabAdminListSellerApplications.pending
        }

    private fun identityTabOf(tab: String): AdminMonitoringApi.TabAdminListIdentityReviews = when (tab) {
        "action" -> AdminMonitoringApi.TabAdminListIdentityReviews.action
        "approved" -> AdminMonitoringApi.TabAdminListIdentityReviews.approved
        "rejected" -> AdminMonitoringApi.TabAdminListIdentityReviews.rejected
        else -> AdminMonitoringApi.TabAdminListIdentityReviews.pending
    }

    private fun dealsTabOf(tab: String): AdminMonitoringApi.TabAdminListDeals = when (tab) {
        "disputed" -> AdminMonitoringApi.TabAdminListDeals.disputed
        "done" -> AdminMonitoringApi.TabAdminListDeals.done
        else -> AdminMonitoringApi.TabAdminListDeals.active
    }

    private fun disputesTabOf(tab: String): AdminMonitoringApi.TabAdminListDisputes = when (tab) {
        "mine" -> AdminMonitoringApi.TabAdminListDisputes.mine
        "closed" -> AdminMonitoringApi.TabAdminListDisputes.closed
        else -> AdminMonitoringApi.TabAdminListDisputes.`open`
    }

    private fun closuresTabOf(tab: String): AdminMonitoringApi.TabAdminListClosureRequests =
        if (tab == "closed") {
            AdminMonitoringApi.TabAdminListClosureRequests.closed
        } else {
            AdminMonitoringApi.TabAdminListClosureRequests.`open`
        }

    private fun returnsTabOf(tab: String): AdminReturnsApi.TabAdminListReturns = when (tab) {
        "action" -> AdminReturnsApi.TabAdminListReturns.action
        "done" -> AdminReturnsApi.TabAdminListReturns.done
        else -> AdminReturnsApi.TabAdminListReturns.pending
    }

    private fun supportTabOf(tab: String): AdminSupportApi.TabAdminListSupportTickets = when (tab) {
        "mine" -> AdminSupportApi.TabAdminListSupportTickets.mine
        "closed" -> AdminSupportApi.TabAdminListSupportTickets.closed
        else -> AdminSupportApi.TabAdminListSupportTickets.`open`
    }

    private fun auditActorOf(tab: String): AdminMonitoringApi.ActorTypeAdminListAuditLog? = when (tab) {
        "ADMIN" -> AdminMonitoringApi.ActorTypeAdminListAuditLog.ADMIN
        "SELLER" -> AdminMonitoringApi.ActorTypeAdminListAuditLog.SELLER
        "CUSTOMER" -> AdminMonitoringApi.ActorTypeAdminListAuditLog.CUSTOMER
        "SYSTEM" -> AdminMonitoringApi.ActorTypeAdminListAuditLog.SYSTEM
        "ANONYMOUS" -> AdminMonitoringApi.ActorTypeAdminListAuditLog.ANONYMOUS
        else -> null
    }

    // MARK: - SAFE-DEALS

    /**
     * The generated client types every integer as nullable, but the server always sends these (they are `required`
     * in admin.v1.json). A money figure that is absent is a broken answer, not a zero: refusing it keeps a payout
     * screen from ever showing 0 ج.م for a deal that owes money.
     */
    private fun missing(field: String): Nothing = throw AdminFailure("invalid_response", "deal field missing: $field")

    override suspend fun dealReleaseQueue(): DealReleaseQueue {
        val r = call { deals.adminDealReleaseQueueWithHttpInfo() }
        return DealReleaseQueue(
            kycThreshold = r.kycThreshold ?: missing("kycThreshold"),
            items = r.items.map { x ->
                DealReleaseItem(
                    dealId = x.dealId.toString(),
                    number = x.number ?: missing("number"),
                    dealType = x.dealType,
                    title = x.title,
                    buyerPays = x.buyerPays ?: missing("buyerPays"),
                    feeAmount = x.feeAmount ?: missing("feeAmount"),
                    feeBps = x.feeBps ?: missing("feeBps"),
                    feePayer = x.feePayer,
                    buyerFeeAmount = x.buyerFeeAmount ?: missing("buyerFeeAmount"),
                    sellerFeeAmount = x.sellerFeeAmount ?: missing("sellerFeeAmount"),
                    payout = x.payout ?: missing("payout"),
                    receiptBasis = x.receiptBasis,
                    entitledAt = x.entitledAt,
                    payeeName = x.payeeName,
                    payeeIdentity = x.payeeIdentity,
                    releaseLocked = x.releaseLocked,
                    lockReason = x.lockReason,
                )
            },
        )
    }

    override suspend fun dealReports(status: String?, type: String?): List<DealReportRow> {
        val r = call {
            deals.adminDealReportsWithHttpInfo(
                status = dealReportStatusOf(status),
                type = dealTypeOf(type),
            )
        }
        return r.items.map { x ->
            DealReportRow(
                id = x.id.toString(),
                dealId = x.dealId.toString(),
                number = x.number ?: missing("number"),
                dealType = x.dealType,
                reporterName = x.reporterName,
                reason = x.reason,
                note = x.note,
                status = x.status,
                createdAt = x.createdAt,
            )
        }
    }

    override suspend fun reviewDealReport(reportId: String, action: String, note: String, idempotencyKey: String) {
        call {
            deals.adminReviewDealReportWithHttpInfo(
                uuid(reportId),
                idempotencyKey,
                AdminReviewDealReportRequest(
                    action = if (action == "CLOSED") {
                        AdminReviewDealReportRequest.Action.CLOSED
                    } else {
                        AdminReviewDealReportRequest.Action.REVIEWED
                    },
                    note = note,
                ),
            )
        }
    }

    override suspend fun safeDealsSettings(): List<SafeDealsSetting> {
        val r = call { settings.adminSafeDealsSettingsWithHttpInfo() }
        return r.items.map { x ->
            SafeDealsSetting(
                key = x.key,
                kind = x.kind.value,
                intValue = x.intValue,
                enumValue = x.enumValue,
                min = x.min,
                max = x.max,
                options = x.options,
            )
        }
    }

    override suspend fun updateSafeDealsSetting(
        key: String,
        intValue: Int?,
        enumValue: String?,
        reason: String,
        idempotencyKey: String,
    ): SafeDealsSetting {
        val x = call {
            settings.adminUpdateSafeDealsSettingWithHttpInfo(
                idempotencyKey,
                AdminUpdateSafeDealsSettingRequest(
                    key = key,
                    intValue = intValue,
                    enumValue = enumValue,
                    reason = reason,
                ),
            )
        }
        return SafeDealsSetting(
            key = x.key,
            kind = x.kind.value,
            intValue = x.intValue,
            enumValue = x.enumValue,
            min = x.min,
            max = x.max,
            options = x.options,
        )
    }

    private fun dealReportStatusOf(status: String?): AdminDealsApi.StatusAdminDealReports? = when (status) {
        "OPEN" -> AdminDealsApi.StatusAdminDealReports.OPEN
        "REVIEWED" -> AdminDealsApi.StatusAdminDealReports.REVIEWED
        "CLOSED" -> AdminDealsApi.StatusAdminDealReports.CLOSED
        else -> null
    }

    private fun dealTypeOf(type: String?): AdminDealsApi.TypeAdminDealReports? = when (type) {
        "PRODUCT" -> AdminDealsApi.TypeAdminDealReports.PRODUCT
        "SERVICE" -> AdminDealsApi.TypeAdminDealReports.SERVICE
        "ADVANCE" -> AdminDealsApi.TypeAdminDealReports.ADVANCE
        else -> null
    }

    private fun safetyStatusOf(status: String?): AdminSafetyApi.StatusAdminListSafetyReports? = when (status) {
        "NEW" -> AdminSafetyApi.StatusAdminListSafetyReports.NEW
        "UNDER_REVIEW" -> AdminSafetyApi.StatusAdminListSafetyReports.UNDER_REVIEW
        "REMOVED" -> AdminSafetyApi.StatusAdminListSafetyReports.REMOVED
        "REJECTED" -> AdminSafetyApi.StatusAdminListSafetyReports.REJECTED
        else -> null
    }

    private fun classifiedStatusOf(status: String?): AdminClassifiedsApi.StatusAdminClassifiedQueue? = when (status) {
        "PENDING" -> AdminClassifiedsApi.StatusAdminClassifiedQueue.PENDING
        "ACTIVE" -> AdminClassifiedsApi.StatusAdminClassifiedQueue.ACTIVE
        "REJECTED" -> AdminClassifiedsApi.StatusAdminClassifiedQueue.REJECTED
        else -> null
    }

    /**
     * The generated client returns the problem body as a string; the code inside it is what the screens act on
     * (`step_up_required` opens the step-up prompt, `mfa_required` sends the user back to the MFA gate).
     *
     * [code] is the code the interceptor read off the wire for this very call. It is needed because the document declares
     * no content on its error answers, so the generated error type usually carries no body: without it a 401 that means
     * `step_up_required` read as `unauthenticated`, and a sensitive action signed the operator out instead of asking for
     * a code (REFUSAL-ADMIN-01).
     */
    private fun failureFor(status: Int, body: String?, code: String? = null): AdminFailure {
        val resolved = code ?: problemCode(body) ?: when (status) {
            401 -> "unauthenticated"
            403 -> "forbidden"
            404 -> "not_found"
            409 -> "conflict"
            422 -> "validation_failed"
            429 -> "rate_limited"
            else -> "http_$status"
        }
        // The problem document's per-field reasons travel with the refusal so the sign-in can tell a CAPTCHA demand
        // (`fieldErrors.captcha`, SEC-194) from any other validation failure. Empty on every other answer.
        return AdminFailure(resolved, "http_$status", transient = status >= 500, fieldErrors = fieldErrorsOf(body))
    }

    // == Push token (the registration in AdminPush) ==

    override suspend fun savePushToken(token: String, idempotencyKey: String) {
        call { account.adminSaveMyPushTokenWithHttpInfo(idempotencyKey, AdminSaveMyPushTokenRequest(token = token)) }
    }

    override suspend fun deletePushToken(idempotencyKey: String) {
        call { account.adminDeleteMyPushTokenWithHttpInfo(idempotencyKey) }
    }

    // == Public content (the terms and the privacy policy) ==
    //
    // The admin spec carries no content operation and this module generates its client from the admin spec alone, so this
    // one call is a plain GET on the app's own OkHttp client - the same pinning and timeouts as every generated call - and
    // the answer is read here. The endpoint is public (`security: []`), which is what lets the screen open from the sign-in
    // screen: the store review asks for the privacy policy inside the app, and a reviewer has no admin account.
    override suspend fun legalDocument(slug: String): AdminLegalDocument = withContext(Dispatchers.IO) {
        val request = Request.Builder().url("$baseUrl/api/v1/content/legal/$slug").get().build()
        http.newCall(request).execute().use { response ->
            val body = response.body?.string().orEmpty()
            if (!response.isSuccessful) throw failureFor(response.code, body)
            val document = runCatching { Json.parseToJsonElement(body).jsonObject }.getOrNull()
                ?: throw AdminFailure("invalid_response", "legal document")
            AdminLegalDocument(
                slug = document.str("slug") ?: slug,
                title = document.str("title").orEmpty(),
                body = document.str("body").orEmpty(),
                approved = document["approved"]?.jsonPrimitive?.booleanOrNull ?: false,
            )
        }
    }

    private suspend fun <T> call(block: () -> ApiResponse<T?>): T = withContext(Dispatchers.IO) {
        // A refusal left by an earlier call on this thread must never be read as this call's answer.
        ProblemCodes.take()
        when (val response = block()) {
            is Success<*> -> (response.data as? T) ?: throw AdminFailure("invalid_response", "empty body")
            is ClientError<*> -> {
                // The interceptor read this call's problem document off the wire; the generated error type usually has
                // no body to offer (the document declares no content on its error answers).
                val refusal = ProblemCodes.take()
                throw failureFor(response.statusCode, refusal?.body ?: response.body as? String, refusal?.code)
            }
            is ServerError<*> -> throw AdminFailure("server_error", response.message, transient = true)
            else -> throw AdminFailure("unexpected_response")
        }
    }
}

/** The problem document's `fieldErrors`: field name to the server's reasons for it, empty when the body has none. */
private fun fieldErrorsOf(body: String?): Map<String, List<String>> {
    if (body.isNullOrBlank()) return emptyMap()
    val fields = runCatching {
        Json.parseToJsonElement(body).jsonObject["fieldErrors"]?.jsonObject
    }.getOrNull() ?: return emptyMap()
    return fields.mapValues { (_, reasons) ->
        runCatching { reasons.jsonArray.mapNotNull { it.jsonPrimitive.contentOrNull } }.getOrDefault(emptyList())
    }
}

private fun problemCode(body: String?): String? {
    if (body.isNullOrBlank()) return null
    return runCatching {
        Json.parseToJsonElement(body).jsonObject["code"]?.jsonPrimitive?.contentOrNull
    }.getOrNull()
}

private fun DetailField.withSuffix(value: String): DetailField =
    if (value.isEmpty()) this else copy(text = listOfNotNull(text, value).joinToString(" $SEP "))

private fun DetailField.withLabel(value: String): DetailField = copy(label = value)

private fun Map<String, JsonElement?>.str(key: String): String? = this[key]?.jsonPrimitive?.contentOrNull

private fun Map<String, JsonElement?>.num(key: String): Int? = this[key]?.jsonPrimitive?.intOrNull

private fun Map<String, JsonElement?>.date(key: String): OffsetDateTime? =
    str(key)?.let { runCatching { OffsetDateTime.parse(it) }.getOrNull() }
