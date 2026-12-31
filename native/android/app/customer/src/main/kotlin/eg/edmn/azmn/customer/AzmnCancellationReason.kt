package eg.edmn.azmn.customer

/**
 * The reason a seller has to write before accepting a cancellation, measured the way the server measures it.
 *
 * `src/server/modules/_shared.ts` defines `reasonSchema = z.string().trim().min(3)`, and
 * `src/server/modules/commerce/fulfilment.ts` runs `requireReason(note)` on an accepted cancellation. The screen sent no
 * note at all, so that step could never succeed; the Flutter app this one mirrors filled the field with a sentence the app
 * wrote, which the buyer and the record then read as the seller's own words. The seller types it now, and this is the rule
 * the button follows.
 */
object AzmnCancellationReason {
    /** The server's minimum, counted after trimming. */
    const val minimumLength = 3

    /** The text to send, or null when it is too short to be accepted. */
    fun note(text: String): String? {
        val trimmed = text.trim()
        return if (trimmed.length >= minimumLength) trimmed else null
    }
}
