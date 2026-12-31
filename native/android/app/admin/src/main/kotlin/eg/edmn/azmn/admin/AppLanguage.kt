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
 * Flutter app puts it, and it lasts until the app closes.
 *
 * It is NOT stored. The Flutter admin app never stored a language: `SecureAppPrefs` exists only in the customer app
 * (`apps/customer_mobile/lib/src/providers.dart:128-142`) and the admin providers build the fallback locale directly, so a
 * choice made in the admin app is gone on the next launch there too. NATIVE-ADMIN-LANG-1 wrote it to SharedPreferences;
 * this replaces that, because a native app that keeps a choice Flutter drops is a visible difference.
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
    /** Arabic: the language the app speaks unless the user says otherwise. */
    const val FALLBACK = "ar"
    /** The other language the generated resources carry. */
    const val ENGLISH = "en"

    /** The language in force in this process. Compose state, so a switch redraws without a restart. */
    var current by mutableStateOf(FALLBACK)
        private set

    /** Puts the choice in force for this session only: the tree redraws in it and the next launch starts Arabic again. */
    fun select(code: String) {
        current = if (code == ENGLISH) ENGLISH else FALLBACK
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
