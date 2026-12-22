package eg.edmn.azmn.admin

/**
 * One confirmation: the words a screen shows before it changes something on the server, and how its button looks.
 *
 * [messageArg] fills the one placeholder any of these messages has (the assignee's name); everything else is a whole
 * sentence on its own.
 */
data class AdminConfirmation(
    val titleRes: Int,
    val messageRes: Int,
    /**
     * True for the actions that cannot be undone from the app: removing content, and cutting a session. Their confirm
     * button carries the danger colour, so the one tap that matters does not look like the one that does not.
     */
    val danger: Boolean,
    val messageArg: String? = null,
)

/**
 * The confirmation every admin write asks for first.
 *
 * ADMIN-CONFIRM-01: the console used to run all nine of these from the first tap - a safety removal, a rejected ad, and
 * `sessions.revoke-others`, which signs every other device out of the account, with nothing in between. The owner asked
 * for one shared step whose sentence names what is about to happen, so the reviewer reads the consequence rather than a
 * generic "are you sure". The text lives in the ARB with the rest of the strings; this file only says which sentence
 * belongs to which action and which of them are dangerous.
 *
 * Every confirmation is declared here rather than inline at the nine call sites, so the test can hold the whole set:
 * one sentence each, one title, and exactly the four dangerous actions.
 */
object AdminConfirmations {
    /** Assign a dispute to a colleague: the message names them. */
    fun assign(name: String) = AdminConfirmation(
        titleRes = R.string.admin_confirm_title,
        messageRes = R.string.admin_confirm_assign,
        danger = false,
        messageArg = name,
    )

    val note = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_note, danger = false)
    val reply = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_reply, danger = false)
    val safetyStart = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_safety_start, danger = false)

    /** Removing content: not undoable from the app. */
    val safetyRemove = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_safety_remove, danger = true)

    val safetyReject = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_safety_reject, danger = false)
    val classifiedPublish =
        AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_classified_publish, danger = false)
    val classifiedReject =
        AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_classified_reject, danger = false)

    /** Cutting a session: the device is signed out and the person has to sign in again. */
    val revokeSession = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_revoke_session, danger = true)

    val revokeOthers = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_revoke_others, danger = true)
    val revokeUser = AdminConfirmation(R.string.admin_confirm_title, R.string.admin_confirm_revoke_user, danger = true)

    /** Every confirmation the screens can show, except [assign] which needs the name it is given. */
    /** SAFE-DEALS: closing a deal report is final from the app, so it carries the danger colour; reviewing it is not. */
    val dealReportReview = AdminConfirmation(
        titleRes = R.string.admin_confirm_title,
        messageRes = R.string.admin_confirm_deal_report_review,
        danger = false,
    )

    val dealReportClose = AdminConfirmation(
        titleRes = R.string.admin_confirm_title,
        messageRes = R.string.admin_confirm_deal_report_close,
        danger = true,
    )

    val all: List<AdminConfirmation> = listOf(
        note,
        reply,
        safetyStart,
        safetyRemove,
        safetyReject,
        classifiedPublish,
        classifiedReject,
        revokeSession,
        revokeOthers,
        revokeUser,
        dealReportReview,
        dealReportClose,
    )
}

/** The action waiting behind a confirmation, with the words that describe it. */
class ConfirmRequest(val confirmation: AdminConfirmation, val run: () -> Unit)
