package eg.edmn.azmn.core.network

import okhttp3.CertificatePinner

/**
 * Certificate pinning for the admin app (SEC-163). Pins are public information (the SHA-256 of a server certificate),
 * so they are a build input, not a secret.
 *
 * Two decisions are deliberate:
 *  - **production only.** Staging runs on a host whose certificate is rotated by the platform, so a pin there breaks
 *    builds and app installs for no security gain: staging carries no real money and no real customer data.
 *  - **always two pins.** The current certificate and the next one, so a routine renewal does not lock every installed
 *    copy out of the server. The caller passes them, comma separated, in the `sha256/base64` form
 *    docs/mobile/CERT_PINNING.md uses; an empty string means "no pinning", which is what a debug build gets.
 */
object CertificatePinning {
    /** The host the pins belong to. Pinning a hostname that is not the API host pins nothing. */
    const val PRODUCTION_HOST = "edmneg.com"

    fun pinner(pins: String): CertificatePinner? {
        val parsed = pins.split(',')
            .map { it.trim() }
            .filter { it.startsWith("sha256/") && it.length > "sha256/".length }
        if (parsed.isEmpty()) return null
        val builder = CertificatePinner.Builder()
        for (pin in parsed) builder.add(PRODUCTION_HOST, pin)
        return builder.build()
    }
}
