package eg.edmn.azmn.core.session

/** The device block every auth call sends (the server binds a session to an installation). */
data class Device(
    val installationId: String,
    val platform: String,
    val deviceName: String?,
    val appVersion: String,
)

/** What the server returns on a successful sign-in or refresh. */
data class TokenSet(
    val userId: String,
    val fullName: String,
    val accessToken: String,
    val accessTokenExpiresAt: Long,
    val refreshToken: String,
    val sessionExpiresAt: Long?,
)

/**
 * The two calls this module needs. The network module implements it with the generated client; tests implement it with
 * a script of answers, which is what makes refresh and expiry testable without a server.
 */
interface AuthGateway {
    suspend fun signIn(identifier: String, password: String, device: Device): TokenSet

    /**
     * Sign in with the captcha answer the login screen collected. The token is optional: `null` means the screen had no
     * captcha to solve, which is what every caller that knows nothing about captchas sends.
     *
     * The default delegates to the three-argument call, so a gateway that has not been taught to send the token keeps
     * compiling and behaves exactly as before. [GeneratedAuthGateway] overrides it and puts the token in the request
     * body; the admin gateway overrides it the same way when it collects one.
     */
    suspend fun signIn(identifier: String, password: String, device: Device, captchaToken: String?): TokenSet =
        signIn(identifier, password, device)

    /**
     * Create the account. The server answers with a full session, exactly as a sign-in does, so the caller does not
     * have to sign in again after registering.
     */
    suspend fun register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Boolean,
        device: Device,
    ): TokenSet = throw AuthFailure("unsupported", "this gateway has no account creation")

    /**
     * Rotate the tokens. The server's refresh answer carries tokens only, so the returned [TokenSet] has empty
     * `userId`/`fullName`: the identity already stored on the device is kept (see [SessionManager]).
     */
    suspend fun refresh(refreshToken: String, installationId: String): TokenSet

    suspend fun signOut(accessToken: String)
}

/**
 * A refusal the UI can name. `code` is the server's problem code; every thrower sends one (a problem code, or
 * `AzmnApi.codeFor`, which answers `http_<status>` at worst), so a null code is unreachable in practice and the
 * `?: "unknown"` fallback at each load site is defensive only. The type stays nullable because narrowing it would touch
 * every throw site and reader for no behaviour change; the fallback reads "unknown" rather than "network", so a missing
 * code is never mistaken for a network failure.
 *
 * [transient] is the difference between "this device is no longer signed in" and "the server had a bad minute": a 5xx
 * keeps the session, so the caller is told to try again instead of being sent back to the login screen.
 */
class AuthFailure(
    val code: String?,
    message: String? = null,
    cause: Throwable? = null,
    val transient: Boolean = false,
) : Exception(message, cause)
