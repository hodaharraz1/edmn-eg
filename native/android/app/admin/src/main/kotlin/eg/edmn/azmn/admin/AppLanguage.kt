package eg.edmn.azmn.admin

import android.content.Context
import android.content.res.Configuration
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import java.util.Locale

/**
 * The language the app speaks, and the only place that decides it.
 *
 * Arabic is the default whatever the phone is set to: the Flutter admin app is Arabic-first
 * (`apps/admin_mobile/lib/src/providers.dart:57` builds `EdmnLocales.fallback`), so a phone set to English must not turn
 * the app English by itself. English is reachable only from the button in the home screen's top bar, the place the
 * Flutter app puts it, and the answer is stored under the same key NATIVE-LANG-1 and NATIVE-LANG-2 write (`locale`), so
 * the native apps agree on where the choice lives.
 *
 * The generated resources already carry both languages: `values/` is Arabic and `values-en/` is English, copied into
 * this module by `syncAdminStrings` (one ARB, one output). What was left to the device was the choice, and that is what
 * [wrap] takes over: the base context is rebuilt with the stored locale, so every `stringResource` answers in it.
 *
 * [current] is Compose state, so the button that flips the language redraws the tree at once. NATIVE-LANG-2 used
 * `Activity.recreate()` for the customer app; here that would drop an admin back to the sign-in screen and its TOTP step
 * on every switch, and the Flutter app switches in place and keeps the session, so this app does the same.
 */
object AppLanguage {
    /** The preference file. The app has no other preferences, so it owns its own. */
    private const val PREFS = "azmn.language"
    /** The stored key, the one the other native apps write. */
    const val KEY = "locale"
    /** Arabic: the language the app speaks unless the user says otherwise. */
    const val FALLBACK = "ar"
    /** The other language the generated resources carry. */
    const val ENGLISH = "en"

    /** The language in force in this process. Compose state, so a switch redraws without a restart. */
    var current by mutableStateOf(FALLBACK)
        private set

    /** The language in force: the stored answer, or Arabic when nothing usable is stored. */
    fun stored(base: Context): String {
        val value = base.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
        return if (value == ENGLISH) ENGLISH else FALLBACK
    }

    /** Reads the stored answer into [current]. Called once at launch, before the first layout. */
    fun load(base: Context) {
        current = stored(base)
    }

    /** Records the user's choice and puts it in force: the tree redraws in it. */
    fun select(base: Context, code: String) {
        val next = if (code == ENGLISH) ENGLISH else FALLBACK
        base.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, next).apply()
        current = next
    }

    /** The base context, re-laid-out in a language: a phone set to English still starts Arabic. */
    fun wrap(base: Context, code: String = current): Context {
        val locale = Locale(code)
        val configuration = Configuration(base.resources.configuration)
        configuration.setLocale(locale)
        configuration.setLayoutDirection(locale)
        return base.createConfigurationContext(configuration)
    }

    /** The language's own name, so the button never carries a hard-coded word. */
    fun displayName(code: String): String {
        val locale = Locale(code)
        return locale.getDisplayName(locale)
    }
}
