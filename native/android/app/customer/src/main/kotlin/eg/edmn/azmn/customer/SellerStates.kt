package eg.edmn.azmn.customer

import androidx.annotation.StringRes
import eg.edmn.azmn.core.design.AzmnTone

/**
 * The words the store surface uses. Every one of them is the server's code turned into a string resource, and a code
 * this build does not know returns null so the screen can print the code itself instead of inventing a label for it
 * (the Flutter screens do the same: `_ => s`).
 *
 * The steps an order offers come from the server's `allowedActions`; this list is only the order they are drawn in.
 */
val SELLER_STEPS: List<String> = listOf(
    "CONFIRM_ORDER",
    "START_PROCESSING",
    "MARK_READY_TO_SHIP",
    "MARK_SHIPPED",
    "ACCEPT_CANCELLATION",
)

/** The steps of [SELLER_STEPS] the server currently offers, in drawing order. */
fun sellerStepsFor(allowedActions: List<String>): List<String> =
    SELLER_STEPS.filter { allowedActions.contains(it) }

@StringRes
fun sellerStatusLabel(status: String): Int? = when (status.uppercase()) {
    "APPROVED" -> R.string.seller_active
    "RESTRICTED" -> R.string.seller_restricted
    "DRAFT" -> R.string.seller_draft
    "PENDING_REVIEW" -> R.string.seller_pending_review
    "MORE_INFO_REQUIRED" -> R.string.seller_more_info
    "SUSPENDED" -> R.string.seller_suspended
    "REJECTED" -> R.string.seller_rejected
    else -> null
}

fun sellerStatusTone(status: String): AzmnTone =
    if (status.uppercase() == "APPROVED") AzmnTone.Success else AzmnTone.Warning

@StringRes
fun productStatusLabel(status: String): Int? = when (status.uppercase()) {
    "LIVE" -> R.string.product_live
    "DRAFT" -> R.string.product_draft
    "SUBMITTED", "UNDER_REVIEW" -> R.string.product_in_review
    "REJECTED" -> R.string.product_rejected
    "SUSPENDED" -> R.string.product_suspended
    "ARCHIVED" -> R.string.product_archived
    else -> null
}

fun productStatusTone(status: String): AzmnTone =
    if (status.uppercase() == "LIVE") AzmnTone.Success else AzmnTone.Info

@StringRes
fun sellerRoleLabel(role: String): Int? = when (role.uppercase()) {
    "STORE_OWNER" -> R.string.role_owner
    "STORE_MANAGER" -> R.string.role_manager
    "CATALOG_MANAGER" -> R.string.role_catalog
    "ORDER_MANAGER" -> R.string.role_orders
    "FINANCE" -> R.string.role_finance
    "SUPPORT" -> R.string.role_support
    else -> null
}

@StringRes
fun identityLabel(status: String): Int = when (status.uppercase()) {
    "APPROVED" -> R.string.id_approved
    "PENDING_REVIEW" -> R.string.id_pending
    "MORE_INFO_REQUIRED", "REVERIFICATION_REQUIRED" -> R.string.id_more_info
    "REJECTED" -> R.string.id_rejected
    else -> R.string.id_incomplete
}

fun identityTone(status: String): AzmnTone = when (status.uppercase()) {
    "APPROVED" -> AzmnTone.Success
    "PENDING_REVIEW" -> AzmnTone.Warning
    "REJECTED" -> AzmnTone.Danger
    else -> AzmnTone.Info
}

@StringRes
fun sellerStepLabel(step: String): Int? = when (step) {
    "CONFIRM_ORDER" -> R.string.step_confirm_order
    "START_PROCESSING" -> R.string.step_start_processing
    "MARK_READY_TO_SHIP" -> R.string.step_mark_ready
    "MARK_SHIPPED" -> R.string.step_mark_shipped
    "ACCEPT_CANCELLATION" -> R.string.step_accept_cancellation
    else -> null
}

@StringRes
fun couponStatusLabel(status: String): Int? = when (status.uppercase()) {
    "DRAFT" -> R.string.coupon_status_draft
    "PENDING" -> R.string.coupon_status_pending
    "ACTIVE" -> R.string.coupon_status_active
    "PAUSED" -> R.string.coupon_status_paused
    "EXPIRED" -> R.string.coupon_status_expired
    else -> null
}

@StringRes
fun flashStatusLabel(status: String): Int? = when (status.uppercase()) {
    "PENDING" -> R.string.flash_status_pending
    "ACTIVE" -> R.string.flash_status_active
    "REJECTED" -> R.string.flash_status_rejected
    "ENDED" -> R.string.flash_status_ended
    "CANCELLED" -> R.string.flash_status_cancelled
    else -> null
}

fun flashStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "ACTIVE" -> AzmnTone.Success
    "REJECTED" -> AzmnTone.Danger
    else -> AzmnTone.Warning
}

/** A payout request's state, in the words the wallet uses for the same states. */
@StringRes
fun payoutStatusLabel(status: String): Int? = when (status.uppercase()) {
    "PENDING", "UNDER_REVIEW" -> R.string.payout_under_review
    "PROCESSING" -> R.string.payout_processing
    "PAID" -> R.string.payout_paid
    "REJECTED" -> R.string.payout_rejected
    "UNCERTAIN" -> R.string.payout_uncertain
    "NOT_TRANSFERRED" -> R.string.payout_not_transferred
    else -> null
}

fun payoutStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "PAID" -> AzmnTone.Success
    "REJECTED" -> AzmnTone.Danger
    "UNCERTAIN", "NOT_TRANSFERRED" -> AzmnTone.Warning
    else -> AzmnTone.Info
}

/** The dashboard's period, in the words the Flutter board uses; an unknown key falls back to the 90 day label. */
@StringRes
fun dashboardPeriodLabel(period: String): Int = when (period) {
    "today" -> R.string.dash_today
    "7d" -> R.string.dash7d
    "30d" -> R.string.dash30d
    else -> R.string.dash90d
}
