package eg.edmn.azmn.admin

/**
 * The monitoring screens, as data: title, the server permission that opens the screen, its tabs and whether a row opens
 * a detail. One list screen renders all of them, exactly like the Flutter `monitorSpecs` table - a new queue is a row
 * here, not a new screen.
 *
 * The permission decides only whether the entry is drawn: the server enforces it on every call regardless, so a screen
 * reached with a stale profile still cannot read anything.
 */
data class MonitorSpec(
    val id: String,
    val permission: String,
    /** A second permission that also opens the screen (the console page accepts either). */
    val alsoPermission: String? = null,
    val titleRes: Int,
    val tabs: List<MonitorTab>,
    val searchHintRes: Int? = null,
    val hasDetail: Boolean = true,
) {
    fun allowedFor(permissions: List<String>): Boolean =
        permissions.contains(permission) || (alsoPermission != null && permissions.contains(alsoPermission))
}

/**
 * A tab: a server value and its label. The audit log's actor tabs keep the server's own words ("ADMIN", "SELLER", ...)
 * because the Flutter screen does too - they are values, not sentences.
 */
data class MonitorTab(val key: String, val labelRes: Int = 0, val literal: String? = null)

val monitorSpecs: List<MonitorSpec> = listOf(
    // PKG-PROMO-01: promotions oversight (read-only; creation + maker/checker approval stay on the web console).
    MonitorSpec(
        id = "coupons",
        permission = "promo.manage",
        titleRes = R.string.admin_coupons,
        tabs = listOf(
            MonitorTab("all", R.string.admin_tab_all),
            MonitorTab("ACTIVE", R.string.admin_tab_active),
            MonitorTab("PENDING_APPROVAL", R.string.admin_tab_pending),
            MonitorTab("PAUSED", R.string.admin_tab_paused),
            MonitorTab("EXPIRED", R.string.admin_tab_expired),
        ),
    ),
    MonitorSpec(
        id = "flash-deals",
        permission = "promo.manage",
        titleRes = R.string.admin_flash_deals,
        tabs = listOf(
            MonitorTab("PENDING_APPROVAL", R.string.admin_tab_pending),
            MonitorTab("ACTIVE", R.string.admin_tab_active),
            MonitorTab("ENDED", R.string.admin_tab_ended),
            MonitorTab("REJECTED", R.string.admin_tab_rejected),
        ),
        hasDetail = false,
    ),
    MonitorSpec(
        id = "sellers",
        permission = "sellers.review",
        titleRes = R.string.admin_seller_applications,
        tabs = listOf(
            MonitorTab("pending", R.string.admin_tab_pending),
            MonitorTab("info", R.string.admin_tab_needs_info),
        ),
    ),
    MonitorSpec(
        id = "identity",
        permission = "identity.view",
        titleRes = R.string.admin_identity_reviews,
        tabs = listOf(
            MonitorTab("pending", R.string.admin_tab_pending),
            MonitorTab("action", R.string.admin_tab_waiting_customer),
            MonitorTab("approved", R.string.admin_tab_approved),
            MonitorTab("rejected", R.string.admin_tab_rejected),
        ),
    ),
    MonitorSpec(
        id = "orders",
        permission = "orders.view",
        titleRes = R.string.admin_orders,
        tabs = listOf(
            MonitorTab("all", R.string.admin_tab_all_orders),
            MonitorTab("followup", R.string.admin_tab_follow_up),
        ),
        searchHintRes = R.string.admin_search_orders,
    ),
    MonitorSpec(
        id = "deals",
        permission = "deals.view",
        titleRes = R.string.admin_deals,
        tabs = listOf(
            MonitorTab("active", R.string.admin_tab_active),
            MonitorTab("disputed", R.string.admin_tab_disputed),
            MonitorTab("done", R.string.admin_tab_done),
        ),
    ),
    MonitorSpec(
        id = "disputes",
        permission = "disputes.manage",
        titleRes = R.string.admin_disputes,
        tabs = listOf(
            MonitorTab("open", R.string.admin_tab_open),
            MonitorTab("mine", R.string.admin_tab_mine),
            MonitorTab("closed", R.string.admin_tab_closed),
        ),
    ),
    MonitorSpec(
        id = "closures",
        // Same permission as the web /admin/closures page.
        permission = "customers.view",
        alsoPermission = "customers.manage",
        titleRes = R.string.admin_account_closures,
        tabs = listOf(
            MonitorTab("open", R.string.admin_tab_open),
            MonitorTab("closed", R.string.admin_tab_closed),
        ),
        hasDetail = false,
    ),
    MonitorSpec(
        id = "audit",
        permission = "audit.view",
        titleRes = R.string.admin_audit_log,
        // Actor filter as tabs, action as server-side search; keyset paging.
        tabs = listOf(
            MonitorTab("all", R.string.admin_actor_all),
            MonitorTab("ADMIN", literal = "ADMIN"),
            MonitorTab("SELLER", literal = "SELLER"),
            MonitorTab("CUSTOMER", literal = "CUSTOMER"),
            MonitorTab("SYSTEM", literal = "SYSTEM"),
        ),
        searchHintRes = R.string.admin_filter_action,
        hasDetail = false,
    ),
    MonitorSpec(
        id = "returns",
        permission = "returns.manage",
        titleRes = R.string.admin_returns,
        tabs = listOf(
            MonitorTab("pending", R.string.admin_tab_returns_pending),
            MonitorTab("action", R.string.admin_tab_returns_active),
            MonitorTab("done", R.string.admin_tab_returns_done),
        ),
        searchHintRes = R.string.admin_search_returns,
    ),
    MonitorSpec(
        id = "cod",
        permission = "payments.view",
        titleRes = R.string.admin_cod,
        tabs = listOf(
            MonitorTab("awaiting", R.string.admin_tab_cod_awaiting),
            MonitorTab("shortfalls", R.string.admin_tab_cod_shortfalls),
        ),
        hasDetail = false,
    ),
    MonitorSpec(
        id = "customers",
        permission = "customers.view",
        titleRes = R.string.admin_customers,
        tabs = listOf(MonitorTab("all", R.string.admin_tab_all_customers)),
        searchHintRes = R.string.admin_search_customers,
    ),
    MonitorSpec(
        id = "support",
        permission = "support.manage",
        titleRes = R.string.admin_support_inbox,
        tabs = listOf(
            MonitorTab("open", R.string.admin_tab_open),
            MonitorTab("mine", R.string.admin_tab_mine),
            MonitorTab("closed", R.string.admin_tab_closed),
        ),
    ),
    MonitorSpec(
        id = "alerts",
        permission = "notifications.manage",
        alsoPermission = "settings.manage",
        titleRes = R.string.admin_alerts_inbox,
        tabs = listOf(
            MonitorTab("all", R.string.admin_tab_all_alerts),
            MonitorTab("OVERDUE", R.string.admin_stage_overdue),
            MonitorTab("DUE", R.string.admin_stage_due),
            MonitorTab("PRE_DEADLINE", R.string.admin_stage_pre),
        ),
        hasDetail = false,
    ),
)

fun monitorSpec(id: String): MonitorSpec? = monitorSpecs.firstOrNull { it.id == id }
