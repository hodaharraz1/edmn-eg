package eg.edmn.azmn.customer

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.res.Configuration
import eg.edmn.azmn.core.design.AzmnLocale
import java.util.Locale

/**
 * The language the app speaks, and the only place that decides it.
 *
 * Arabic is the default whatever the phone is set to: the Flutter app is Arabic-first (`LocaleController.build()`
 * returns `EdmnLocales.fallback`), so a phone set to English must not turn the app English by itself. English is
 * reachable only from the row on the account screen, and the answer is stored under the same key the Flutter app used
 * (`locale`), so an upgrade keeps the user's choice.
 *
 * The generated resources already carry both languages: `values/` is Arabic and `values-en/` is English
 * (`scripts/native/generate-native-l10n.ts`). What was left to the device was the choice, and that is what
 * [wrap] takes over: the activity's base context is rebuilt with the stored locale, so every `stringResource` in the
 * tree answers in the stored language.
 */
object AppLanguage {
    /** The preference file. The app has no other preferences yet, so it owns its own. */
    private const val PREFS = "azmn.language"
    /** The stored key, the one the Flutter app wrote. */
    const val KEY = "locale"
    /** Arabic: the language the app speaks unless the user says otherwise. */
    const val FALLBACK = "ar"
    /** The other language the generated resources carry. */
    const val ENGLISH = "en"

    /** The language in force: the stored answer, or Arabic when nothing usable is stored. */
    fun stored(base: Context): String {
        val value = base.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)
        return if (value == ENGLISH) ENGLISH else FALLBACK
    }

    /** Records the user's choice. The caller recreates the activity so the new locale takes effect at once. */
    fun save(base: Context, code: String) {
        val next = if (code == ENGLISH) ENGLISH else FALLBACK
        base.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(KEY, next).apply()
    }

    /** The base context, re-laid-out in the stored language: a phone set to English still starts Arabic. */
    fun wrap(base: Context): Context {
        val language = stored(base)
        // Money is written by :core:design, which cannot read this store, so it is told the same answer here.
        AzmnLocale.languageCode = language
        val locale = Locale(language)
        val configuration = Configuration(base.resources.configuration)
        configuration.setLocale(locale)
        configuration.setLayoutDirection(locale)
        return base.createConfigurationContext(configuration)
    }

    /** The language's own name, so the row never carries a hard-coded word. */
    fun displayName(code: String): String {
        val locale = Locale(code)
        return locale.getDisplayName(locale)
    }
}

/** The activity behind a composable's context, so a language change can rebuild it. */
fun Context.findActivity(): Activity? {
    var context: Context = this
    while (context is ContextWrapper) {
        if (context is Activity) return context
        context = context.baseContext
    }
    return null
}
