package eg.edmn.azmn.core.network

/**
 * Where a build talks to, decided at build time exactly as the Flutter app decides it
 * (packages/edmn_core/lib/src/config/app_environment.dart): no runtime switch, and a hosted build is HTTPS only.
 *
 * local      → http://10.0.2.2:3000  (the host machine as seen from the Android emulator)
 * staging    → https://edmn-staging.vercel.app  (what the TestFlight and Play builds actually talk to)
 * production → https://edmneg.com
 */
enum class ApiEnvironment(val baseUrl: String) {
    LOCAL("http://10.0.2.2:3000"),
    STAGING("https://edmn-staging.vercel.app"),
    PRODUCTION("https://edmneg.com");

    val isProduction: Boolean get() = this == PRODUCTION

    companion object {
        /** [flavor] comes from BuildConfig; anything unrecognised is LOCAL, which cannot be shipped by accident. */
        fun fromBuildConfig(flavor: String): ApiEnvironment = when (flavor.lowercase()) {
            "production" -> PRODUCTION
            "staging" -> STAGING
            else -> LOCAL
        }
    }
}
