package eg.edmn.azmn.core.session

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import java.security.KeyStore
import java.util.UUID
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The session on disk: AES/GCM with a key that never leaves the Android Keystore.
 *
 * The tokens are written as one encrypted blob in the app's private preferences. A device that is rooted, or a backup
 * that is restored elsewhere, has the ciphertext but not the key: the Keystore key is generated on this device and is
 * not exportable. The installation id is deliberately stored in clear — it identifies the installation, is sent on
 * every auth call, and must survive a failed decrypt so a corrupted blob does not lock the app out of its own limits.
 *
 * The API used here (`KeyGenParameterSpec`, `KeyProperties`) is API 23+; minSdk is 24 (D2), so no guard is needed.
 */
class KeystoreSessionStore(context: Context) : SessionStore {
    private val prefs = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    override fun read(): AzmnSession? {
        val blob = prefs.getString(KEY_SESSION, null) ?: return null
        return try {
            val raw = Base64.decode(blob, Base64.NO_WRAP)
            val iv = raw.copyOfRange(0, GCM_IV_BYTES)
            val body = raw.copyOfRange(GCM_IV_BYTES, raw.size)
            val cipher = Cipher.getInstance(TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(GCM_TAG_BITS, iv))
            decode(String(cipher.doFinal(body), Charsets.UTF_8))
        } catch (_: Exception) {
            // A blob this build cannot read (key invalidated, restore from another device) is not a session.
            prefs.edit().remove(KEY_SESSION).apply()
            null
        }
    }

    override fun write(session: AzmnSession) {
        val cipher = Cipher.getInstance(TRANSFORMATION)
        cipher.init(Cipher.ENCRYPT_MODE, key())
        val body = cipher.doFinal(encode(session).toByteArray(Charsets.UTF_8))
        val blob = cipher.iv + body
        prefs.edit().putString(KEY_SESSION, Base64.encodeToString(blob, Base64.NO_WRAP)).apply()
    }

    override fun clear() {
        prefs.edit().remove(KEY_SESSION).apply()
    }

    override fun installationId(): String {
        prefs.getString(KEY_INSTALLATION, null)?.let { return it }
        // The server requires 16-128 characters of [A-Za-z0-9_-]; a UUID without dashes is 32.
        val created = UUID.randomUUID().toString().replace("-", "")
        prefs.edit().putString(KEY_INSTALLATION, created).apply()
        return created
    }

    private fun key(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        (keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let { return it.secretKey }
        val generator = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, ANDROID_KEYSTORE)
        generator.init(
            KeyGenParameterSpec.Builder(KEY_ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build(),
        )
        return generator.generateKey()
    }

    private fun encode(session: AzmnSession): String = listOf(
        session.userId,
        session.fullName,
        session.accessToken,
        session.accessTokenExpiresAt.toString(),
        session.refreshToken,
        session.sessionExpiresAt?.toString() ?: "",
        session.installationId,
    ).joinToString(SEPARATOR) { it.replace(SEPARATOR, " ") }

    private fun decode(text: String): AzmnSession? {
        val parts = text.split(SEPARATOR)
        if (parts.size != 7) return null
        return AzmnSession(
            userId = parts[0],
            fullName = parts[1],
            accessToken = parts[2],
            accessTokenExpiresAt = parts[3].toLongOrNull() ?: return null,
            refreshToken = parts[4],
            sessionExpiresAt = parts[5].toLongOrNull(),
            installationId = parts[6],
        )
    }

    private companion object {
        const val PREFS = "azmn_session"
        const val KEY_SESSION = "session"
        const val KEY_INSTALLATION = "installation_id"
        const val KEY_ALIAS = "azmn_session_key"
        const val ANDROID_KEYSTORE = "AndroidKeyStore"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
        const val GCM_IV_BYTES = 12
        const val GCM_TAG_BITS = 128
        // Built from its code point on purpose: a backslash escape here is rewritten by the transport that
        // carries this file as a patch, and the constant is not worth that risk.
        val SEPARATOR = Char(0x1F).toString()
    }
}
