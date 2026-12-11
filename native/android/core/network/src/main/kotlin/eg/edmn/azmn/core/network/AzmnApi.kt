package eg.edmn.azmn.core.network

import eg.edmn.azmn.core.network.api.apis.AccountApi
import eg.edmn.azmn.core.network.api.apis.CatalogApi
import eg.edmn.azmn.core.network.api.apis.AppApi
import eg.edmn.azmn.core.network.api.apis.ContentApi
import eg.edmn.azmn.core.network.api.apis.WalletApi
import eg.edmn.azmn.core.network.api.apis.OrdersApi
import eg.edmn.azmn.core.network.api.apis.ProtectedDealApi
import eg.edmn.azmn.core.network.api.apis.GeoApi
import eg.edmn.azmn.core.network.api.apis.CheckoutApi
import eg.edmn.azmn.core.network.api.apis.CartApi
import eg.edmn.azmn.core.network.api.apis.AddressesApi
import eg.edmn.azmn.core.network.api.apis.QAApi
import eg.edmn.azmn.core.network.api.apis.ReturnsApi
import eg.edmn.azmn.core.network.api.apis.DisputesApi
import eg.edmn.azmn.core.network.api.apis.ReviewsApi
import eg.edmn.azmn.core.network.api.apis.RecentlyViewedApi
import eg.edmn.azmn.core.network.api.apis.InstallmentsApi
import eg.edmn.azmn.core.network.api.apis.PriceAlertsApi
import eg.edmn.azmn.core.network.api.apis.SafetyApi
import eg.edmn.azmn.core.network.api.apis.PaymentsApi
import eg.edmn.azmn.core.network.api.apis.SupportApi
import eg.edmn.azmn.core.network.api.apis.WishlistApi
import eg.edmn.azmn.core.network.api.apis.SellerApi
import eg.edmn.azmn.core.network.api.apis.SellerDashboardApi
import eg.edmn.azmn.core.network.api.apis.SellerQAApi
import eg.edmn.azmn.core.network.api.apis.SellerSetupApi
import eg.edmn.azmn.core.network.api.apis.AuthApi
import eg.edmn.azmn.core.network.api.infrastructure.ClientError
import eg.edmn.azmn.core.network.api.infrastructure.ServerError
import eg.edmn.azmn.core.network.api.infrastructure.Success
import eg.edmn.azmn.core.network.api.models.DeviceInfo
import eg.edmn.azmn.core.network.api.models.LoginRequest
import eg.edmn.azmn.core.network.api.models.Profile
import eg.edmn.azmn.core.network.api.models.RefreshTokenRequest
import eg.edmn.azmn.core.network.api.models.RegisterRequest
import eg.edmn.azmn.core.network.api.models.SessionResult
import eg.edmn.azmn.core.network.api.models.TokenPair
import eg.edmn.azmn.core.session.AuthFailure
import eg.edmn.azmn.core.session.AuthGateway
import eg.edmn.azmn.core.session.Device
import eg.edmn.azmn.core.session.TokenSet
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.OkHttpClient
import java.time.OffsetDateTime

/**
 * The generated client, wired once: one base URL from [ApiEnvironment], one OkHttp client (so pinning, timeouts and the
 * bearer header live in one place), one instance per process.
 *
 * The generated operations are blocking OkHttp calls, so every call here is moved to [Dispatchers.IO]: a Compose frame
 * must never wait on a socket.
 */
/**
 * `baseUrl` and `http` are properties, not private constructor parameters: a feature module adds its own generated API
 * (classifieds, messaging, notifications) as an extension on this class, and it must build that client on the same
 * pinned OkHttp instance instead of creating a second one.
 */
class AzmnApi(val baseUrl: String, val http: OkHttpClient) {
    val auth: AuthApi = AuthApi(baseUrl, http)
    val account: AccountApi = AccountApi(baseUrl, http)
    val catalog: CatalogApi = CatalogApi(baseUrl, http)
    val recentlyViewed: RecentlyViewedApi = RecentlyViewedApi(baseUrl, http)
    val qa: QAApi = QAApi(baseUrl, http)
    val cart: CartApi = CartApi(baseUrl, http)
    val checkout: CheckoutApi = CheckoutApi(baseUrl, http)
    val orders: OrdersApi = OrdersApi(baseUrl, http)
    val payments: PaymentsApi = PaymentsApi(baseUrl, http)
    val wallet: WalletApi = WalletApi(baseUrl, http)
    val addresses: AddressesApi = AddressesApi(baseUrl, http)
    val geo: GeoApi = GeoApi(baseUrl, http)
    val deal: ProtectedDealApi = ProtectedDealApi(baseUrl, http)
    val returns: ReturnsApi = ReturnsApi(baseUrl, http)
    val disputes: DisputesApi = DisputesApi(baseUrl, http)
    val reviews: ReviewsApi = ReviewsApi(baseUrl, http)
    val seller: SellerApi = SellerApi(baseUrl, http)
    val sellerSetup: SellerSetupApi = SellerSetupApi(baseUrl, http)
    val sellerDashboard: SellerDashboardApi = SellerDashboardApi(baseUrl, http)
    val sellerQa: SellerQAApi = SellerQAApi(baseUrl, http)
    val wishlist: WishlistApi = WishlistApi(baseUrl, http)
    val priceAlerts: PriceAlertsApi = PriceAlertsApi(baseUrl, http)
    val installments: InstallmentsApi = InstallmentsApi(baseUrl, http)
    val safety: SafetyApi = SafetyApi(baseUrl, http)
    val support: SupportApi = SupportApi(baseUrl, http)
    val content: ContentApi = ContentApi(baseUrl, http)
    val app: AppApi = AppApi(baseUrl, http)

    suspend fun me(): Profile = withContext(Dispatchers.IO) {
        when (val response = account.getMeWithHttpInfo()) {
            is Success<*> -> (response.data as? Profile) ?: throw AuthFailure("invalid_response", "empty profile")
            is ClientError<*> -> throw AuthFailure(codeFor(response.statusCode), response.message)
            is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
            else -> throw AuthFailure("unexpected_response")
        }
    }

    companion object {
        /**
         * [http] is supplied by the app so pinning and timeouts are decided once, in one place; [token] is read on every
         * request so a refresh (or a sign-out) takes effect on the next call without rebuilding the client. The bearer
         * header is added by an interceptor rather than by the generated client's static token: one process, two apps,
         * and static auth state is a bug waiting for the second caller.
         *
         * [installationId] is the same header the Flutter client sends on every request
         * (`packages/edmn_core/lib/src/api/api_client.dart`): the server rate-limits anonymous traffic per installation
         * (`src/server/api/rate-limit.ts`), so a request without it is throttled as an unknown client.
         */
        fun create(
            environment: ApiEnvironment,
            http: OkHttpClient = OkHttpClient(),
            token: () -> String? = { null },
            installationId: () -> String? = { null },
        ): AzmnApi {
            val authed = http.newBuilder()
                .addInterceptor { chain ->
                    val accessToken = token()
                    val builder = chain.request().newBuilder()
                    if (accessToken.isNullOrBlank()) {
                        builder.removeHeader("Authorization")
                    } else {
                        builder.header("Authorization", "Bearer $accessToken")
                    }
                    installationId()?.takeIf { it.isNotBlank() }?.let { builder.header(INSTALLATION_HEADER, it) }
                    chain.proceed(builder.build())
                }
                .build()
            return AzmnApi(environment.baseUrl, authed)
        }

        /** The per-installation header the server rate-limits by; the Flutter client sends the same one. */
        const val INSTALLATION_HEADER = "X-EDMN-Installation"

        /** The server's problem codes the app acts on; anything else keeps its status as the code. */
        fun codeFor(status: Int): String = when (status) {
            401 -> "unauthenticated"
            403 -> "forbidden"
            404 -> "not_found"
            422 -> "validation"
            429 -> "rate_limited"
            else -> "http_$status"
        }
    }
}

/**
 * [AuthGateway] over the generated client.
 *
 * Errors are mapped, not swallowed: a 401 from `/auth/login` means "wrong credentials" (the server is deliberately
 * vague), while a 429 is the login throttle (SEC-194) and must reach the user as "try again later", not as a bad
 * password. A 5xx or a socket failure is transient, so it stays an exception rather than a refusal — the session
 * module keeps the session when it sees one.
 */
class GeneratedAuthGateway(private val api: AzmnApi) : AuthGateway {
    override suspend fun signIn(identifier: String, password: String, device: Device): TokenSet =
        signIn(identifier, password, device, captchaToken = null)

    override suspend fun signIn(
        identifier: String,
        password: String,
        device: Device,
        captchaToken: String?,
    ): TokenSet =
        withContext(Dispatchers.IO) {
            val request = LoginRequest(
                identifier = identifier,
                password = password,
                device = DeviceInfo(
                    installationId = device.installationId,
                    platform = platformOf(device.platform),
                    deviceName = device.deviceName,
                    appVersion = device.appVersion,
                ),
                captchaToken = captchaToken,
            )
            when (val response = api.auth.loginWithHttpInfo(request, device.installationId)) {
                is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
                is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
                else -> {
                    val body = (response as? Success<SessionResult?>)?.data
                        ?: throw AuthFailure("invalid_response", "empty session")
                    body.toTokenSet()
                }
            }
        }

    override suspend fun register(
        fullName: String,
        email: String,
        phone: String,
        password: String,
        marketingConsent: Boolean,
        device: Device,
    ): TokenSet = withContext(Dispatchers.IO) {
        val request = RegisterRequest(
            fullName = fullName,
            email = email,
            phone = phone,
            password = password,
            marketingConsent = marketingConsent,
            device = DeviceInfo(
                installationId = device.installationId,
                platform = platformOf(device.platform),
                deviceName = device.deviceName,
                appVersion = device.appVersion,
            ),
        )
        when (val response = api.auth.registerWithHttpInfo(request, device.installationId)) {
            is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
            is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
            else -> {
                val body = (response as? Success<SessionResult?>)?.data
                    ?: throw AuthFailure("invalid_response", "empty session")
                body.toTokenSet()
            }
        }
    }

    override suspend fun refresh(refreshToken: String, installationId: String): TokenSet =
        withContext(Dispatchers.IO) {
            val request = RefreshTokenRequest(refreshToken = refreshToken, installationId = installationId)
            when (val response = api.auth.refreshTokenWithHttpInfo(request, installationId)) {
                is ClientError<*> -> throw AuthFailure(AzmnApi.codeFor(response.statusCode), response.message)
                is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
                else -> {
                    val pair = (response as? Success<TokenPair?>)?.data
                        ?: throw AuthFailure("invalid_response", "empty tokens")
                    // A refresh answer carries tokens only; the caller keeps the identity it already has.
                    pair.toTokenSet()
                }
            }
        }

    override suspend fun signOut(accessToken: String): Unit = withContext(Dispatchers.IO) {
        // Best effort by contract: the local session is already gone before this runs, so a refusal here changes
        // nothing the user can see. A 5xx is still worth surfacing to the caller's log, not to the user.
        when (val response = api.auth.logoutWithHttpInfo()) {
            is ServerError<*> -> throw AuthFailure("server_error", response.message, transient = true)
            else -> Unit
        }
    }

    private fun SessionResult.toTokenSet(): TokenSet = TokenSet(
        userId = user.id.toString(),
        fullName = user.fullName,
        accessToken = tokens.accessToken,
        accessTokenExpiresAt = tokens.accessTokenExpiresAt.toEpochMillis(),
        refreshToken = tokens.refreshToken,
        sessionExpiresAt = tokens.sessionExpiresAt.toEpochMillis(),
    )

    private fun TokenPair.toTokenSet(): TokenSet = TokenSet(
        userId = "",
        fullName = "",
        accessToken = accessToken,
        accessTokenExpiresAt = accessTokenExpiresAt.toEpochMillis(),
        refreshToken = refreshToken,
        sessionExpiresAt = sessionExpiresAt.toEpochMillis(),
    )

    /** The generated models already carry `java.time.OffsetDateTime`; the session stores epoch millis. */
    private fun OffsetDateTime.toEpochMillis(): Long = toInstant().toEpochMilli()

    /** The generated enum is the wire contract ("IOS"/"ANDROID"); anything unknown is treated as Android. */
    private fun platformOf(value: String): DeviceInfo.Platform =
        if (value.equals("IOS", ignoreCase = true)) DeviceInfo.Platform.IOS else DeviceInfo.Platform.ANDROID
}
