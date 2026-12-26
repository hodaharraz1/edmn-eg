package eg.edmn.azmn.core.session

/** A store in a variable: what the tests need, nothing more. */
class FakeSessionStore(
    private var session: AzmnSession? = null,
    private var installation: String = "installation-0000000001",
) : SessionStore {
    var writes: Int = 0
        private set
    var clears: Int = 0
        private set

    override fun read(): AzmnSession? = session

    override fun write(session: AzmnSession) {
        this.session = session
        writes++
    }

    override fun clear() {
        session = null
        clears++
    }

    override fun installationId(): String = installation
}

/**
 * A gateway that answers from a script and counts calls. `refreshAnswer` may be set to throw, which is how the tests
 * tell "the server refused" apart from "the network failed".
 */
class FakeAuthGateway(
    private val refreshAnswer: () -> TokenSet,
    private val signInAnswer: () -> TokenSet = { tokens("access-1", "refresh-1") },
) : AuthGateway {
    var signInCalls: Int = 0
        private set
    var registerCalls: Int = 0
        private set
    var refreshCalls: Int = 0
        private set
    var signOutCalls: Int = 0
        private set
    var lastDevice: Device? = null
        private set
    var lastCaptcha: String? = null
        private set

    override suspend fun signIn(identifier: String, password: String, device: Device): TokenSet {
        signInCalls++
        lastDevice = device
        return signInAnswer()
    }

    override suspend fun signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?,
    ): TokenSet {
        lastCaptcha = captchaToken
        return signIn(identifier, password, device)
    }

    override suspend fun register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Boolean,
        device: Device,
    ): TokenSet {
        registerCalls++
        lastDevice = device
        return signInAnswer()
    }

    override suspend fun refresh(refreshToken: String, installationId: String): TokenSet {
        refreshCalls++
        return refreshAnswer()
    }

    override suspend fun signOut(accessToken: String) {
        signOutCalls++
    }
}

fun tokens(
    access: String,
    refresh: String,
    accessExpiresAt: Long = 10_000,
    sessionExpiresAt: Long? = 100_000,
): TokenSet = TokenSet(
    userId = "user-1",
    fullName = "منى",
    accessToken = access,
    accessTokenExpiresAt = accessExpiresAt,
    refreshToken = refresh,
    sessionExpiresAt = sessionExpiresAt,
)

fun session(
    access: String = "access-1",
    refresh: String = "refresh-1",
    accessExpiresAt: Long = 10_000,
    sessionExpiresAt: Long? = 100_000,
): AzmnSession = AzmnSession(
    userId = "user-1",
    fullName = "منى",
    accessToken = access,
    accessTokenExpiresAt = accessExpiresAt,
    refreshToken = refresh,
    sessionExpiresAt = sessionExpiresAt,
    installationId = "installation-0000000001",
)

val device = Device(
    installationId = "installation-0000000001",
    platform = "ANDROID",
    deviceName = "CI",
    appVersion = "0.2.0",
)
