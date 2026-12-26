package eg.edmn.azmn.core.session

/**
 * A signed-in session, exactly as the server described it.
 *
 * Times are epoch milliseconds rather than `java.time` types: minSdk is 24 (D2) and the module has no desugaring, so
 * `Instant` would only be available on API 26+. The server sends ISO-8601 strings; the network layer converts them once.
 */
data class AzmnSession(
    val userId: String,
    val fullName: String,
    val accessToken: String,
    val accessTokenExpiresAt: Long,
    val refreshToken: String,
    val sessionExpiresAt: Long?,
    val installationId: String,
) {
    /** True when the access token is expired, or within [skewMillis] of expiring (a request in flight would 401). */
    fun isAccessExpired(now: Long, skewMillis: Long = DEFAULT_SKEW_MILLIS): Boolean =
        accessTokenExpiresAt - skewMillis <= now

    /** True when the whole session is over: refreshing cannot help and the user has to sign in again. */
    fun isSessionOver(now: Long): Boolean = sessionExpiresAt != null && sessionExpiresAt <= now

    companion object {
        /** Refresh a little early instead of racing the clock. */
        const val DEFAULT_SKEW_MILLIS: Long = 60_000
    }
}
