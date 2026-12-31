package eg.edmn.azmn.admin

/**
 * The limits the admin API itself declares, so a screen cannot build a request the server always rejects.
 *
 * Every number is copied from `openapi/admin.v1.json`, and two of them are stricter on the server than the document
 * says: rejecting a classified ad needs a reason of at least three characters (`decideListing` in the classifieds
 * service) and deciding a safety report needs a note of at least three (`decideReport`). The buttons used to be
 * enabled on "not blank", so a one-letter note went out and came back 422 every time, which is a dead end for the
 * reviewer rather than an error they can fix.
 */
object AdminLimits {
    const val MFA_CODE_LENGTH = 6
    const val IDENTIFIER_MIN = 3
    const val SAFETY_NOTE_MIN = 3
    const val SAFETY_NOTE_MAX = 500
    const val CLASSIFIED_REASON_MIN = 3
    const val CLASSIFIED_REASON_MAX = 500
    const val REVOKE_REASON_MIN = 5
    const val REVOKE_REASON_MAX = 500
    const val MESSAGE_MIN = 2
    const val LONG_TEXT_MAX = 4000

    /**
     * `adminMfaVerify` and `adminStepUp` take `^\d{6}$`; anything else is refused before it leaves the app.
     *
     * The check is ASCII on purpose: `Char.isDigit()` is true for every Unicode digit, so an Arabic-Indic code (the
     * digits at U+0660 to U+0669) passed the guard and came back 422. The server's `\d` is ASCII-only.
     */
    fun isMfaCode(code: String): Boolean = code.length == MFA_CODE_LENGTH && code.all { it in '0'..'9' }

    /** The server trims before it measures, so the guard does too. */
    fun longEnough(text: String, min: Int): Boolean = text.trim().length >= min

    /**
     * `POST /api/v1/admin/users/{userId}/sessions/revoke` takes the account's id in the path, and
     * `openapi/admin.v1.json` declares it as a UUID with this exact pattern. Checked here so a typo is a sentence under
     * the field instead of a server refusal the reviewer cannot act on.
     */
    fun isUserId(value: String): Boolean = USER_ID.matches(value.trim())

    private val USER_ID = Regex(
        "^([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}" +
            "|00000000-0000-0000-0000-000000000000" +
            "|ffffffff-ffff-ffff-ffff-ffffffffffff)\$",
    )
}
