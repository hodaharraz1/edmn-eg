package eg.edmn.azmn.admin

/**
 * Server status code -> the label the app already ships and a tone. Shared by every list and detail screen, exactly like
 * the Flutter `adminStatus`: an unknown code is shown as it is, neutrally, instead of being hidden.
 */
fun adminStatus(code: String): Pair<Int, Tone> = when (code) {
    "PENDING_REVIEW" -> R.string.admin_status_pending_review to Tone.warning
    "MORE_INFO_REQUIRED" -> R.string.admin_status_more_info to Tone.warning
    "REVERIFICATION_REQUIRED" -> R.string.admin_status_reverify to Tone.warning
    "APPROVED" -> R.string.admin_status_approved to Tone.success
    "REJECTED" -> R.string.admin_status_rejected to Tone.danger
    "OPEN" -> R.string.admin_status_open to Tone.danger
    "UNDER_REVIEW" -> R.string.admin_status_under_review to Tone.warning
    "AWAITING_INFORMATION" -> R.string.admin_status_awaiting_info to Tone.warning
    "RESOLVED" -> R.string.admin_status_resolved to Tone.success
    "CLOSED" -> R.string.admin_status_closed to Tone.neutral
    "ACTIVE" -> R.string.admin_status_active to Tone.info
    "DISPUTED" -> R.string.admin_status_disputed to Tone.danger
    "REFUNDED" -> R.string.admin_status_refunded to Tone.neutral
    "SHIPPED" -> R.string.admin_status_shipped to Tone.info
    "PENDING_PAYMENT" -> R.string.status_pending_payment to Tone.warning
    "PAYMENT_UNDER_REVIEW" -> R.string.status_payment_under_review to Tone.warning
    "PAID" -> R.string.status_paid to Tone.info
    "COMPLETED" -> R.string.status_completed to Tone.success
    "PARTIALLY_COMPLETED" -> R.string.status_partially_completed to Tone.success
    "CLOSED_UNFULFILLED" -> R.string.status_closed_unfulfilled to Tone.danger
    "CANCELLED" -> R.string.status_cancelled to Tone.danger
    // Returns
    "COD_COLLECTED" -> R.string.admin_status_cod_collected to Tone.warning
    "REQUESTED" -> R.string.admin_status_return_requested to Tone.warning
    "RETURN_IN_TRANSIT" -> R.string.admin_status_return_in_transit to Tone.info
    "RECEIVED" -> R.string.admin_status_return_received to Tone.info
    "INSPECTION" -> R.string.admin_status_return_inspection to Tone.info
    "REFUND_PENDING" -> R.string.admin_status_refund_pending to Tone.warning
    // Support tickets and customers
    "IN_PROGRESS" -> R.string.admin_status_in_progress to Tone.info
    "WAITING_CUSTOMER" -> R.string.admin_status_waiting_customer to Tone.warning
    "WAITING_SELLER" -> R.string.admin_status_waiting_seller to Tone.warning
    "ESCALATED" -> R.string.admin_status_escalated to Tone.danger
    "SUSPENDED" -> R.string.admin_status_suspended to Tone.danger
    // Alert stages
    "PRE_DEADLINE" -> R.string.admin_stage_pre to Tone.info
    "DUE" -> R.string.admin_stage_due to Tone.warning
    "OVERDUE" -> R.string.admin_stage_overdue to Tone.danger
    else -> UNKNOWN_LABEL to Tone.neutral
}

/** The label for a code the app has no sentence for: the code itself, as the Flutter map does. */
const val UNKNOWN_LABEL: Int = 0

/** What happens next on a return, from its server status (the server's own text is English and is not shown). */
fun adminReturnNextStep(status: String): Int = when (status) {
    "REQUESTED", "UNDER_REVIEW" -> R.string.admin_ret_next_requested
    "APPROVED" -> R.string.admin_ret_next_approved
    "RETURN_IN_TRANSIT" -> R.string.admin_ret_next_in_transit
    "RECEIVED" -> R.string.admin_ret_next_received
    "INSPECTION" -> R.string.admin_ret_next_inspection
    "REFUND_PENDING" -> R.string.admin_ret_next_refund_pending
    "DISPUTED" -> R.string.admin_ret_next_disputed
    else -> R.string.admin_ret_next_closed
}

/** Safety queue statuses have their own sentences (`NEW` is not an order status here). */
fun safetyStatusLabel(status: String): Int = when (status) {
    "NEW" -> R.string.admin_safety_status_new
    "UNDER_REVIEW" -> R.string.admin_safety_status_review
    "REMOVED" -> R.string.admin_safety_status_removed
    "REJECTED" -> R.string.admin_safety_status_rejected
    else -> UNKNOWN_LABEL
}

fun safetyReasonLabel(reason: String): Int = when (reason) {
    "SCAM" -> R.string.admin_safety_reason_scam
    "PROHIBITED_ITEM" -> R.string.admin_safety_reason_prohibited_item
    "COUNTERFEIT" -> R.string.admin_safety_reason_counterfeit
    "INAPPROPRIATE" -> R.string.admin_safety_reason_inappropriate
    "HARASSMENT" -> R.string.admin_safety_reason_harassment
    "WRONG_INFO" -> R.string.admin_safety_reason_wrong_info
    "OTHER" -> R.string.admin_safety_reason_other
    else -> UNKNOWN_LABEL
}

/** Classifieds (maqbara) statuses reuse the customer app's own sentences for the same states. */
fun classifiedStatusLabel(status: String): Int = when (status) {
    "PENDING" -> R.string.classifieds_status_pending
    "ACTIVE" -> R.string.classifieds_status_active
    "REJECTED" -> R.string.classifieds_status_rejected
    else -> UNKNOWN_LABEL
}
