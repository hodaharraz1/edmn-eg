package eg.edmn.azmn.core.design

import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.sp

/**
 * The brand pieces that are not tokens: the text-style bridge into Compose and the one money formatter.
 *
 * Every amount in the app is an integer number of piastres from the server and is formatted here, so a screen can never
 * invent a currency symbol, a decimal separator or a rounding rule of its own. Nothing in this file declares a colour or
 * a size: those live in Tokens.generated.kt, generated from packages/edmn_design/lib/src/tokens.dart.
 */

/**
 * A generated token style as the Compose style the Material components take. The family is the brand face, so every
 * style built from a token draws in Cairo and no screen has to name a font.
 */
fun AzmnTextStyle.toTextStyle(): TextStyle = TextStyle(
    fontSize = size.sp,
    lineHeight = lineHeight.sp,
    fontWeight = weight,
    fontFamily = AzmnCairo,
)

/**
 * EGP amounts, from piastres.
 *
 * The rules match the Flutter app's `egpOf`: whole pounds grouped in threes, piastres shown only when there are any (or
 * when [fixed] asks for them), a minus sign in front for a negative balance, and an em dash for an unknown amount, so a
 * missing figure never looks like a zero.
 */
/**
 * The language money is written in. `AzmnMoney` lives in this module and cannot see the app's stored language, so the
 * app sets this once at launch from the same choice it gives the resources (`AppLanguage.wrap`). Arabic until then,
 * which is the app's default.
 */
object AzmnLocale {
    var languageCode: String = "ar"

    /**
     * A name the server sends in both languages (a governorate, a category): the English one when the app speaks
     * English and the server has one, the Arabic one otherwise.
     */
    fun pick(arabic: String, english: String?): String =
        if (languageCode == "en" && !english.isNullOrBlank()) english else arabic
}

object AzmnMoney {
    // The currency word and the dash are built from code points so every source file in this project stays plain ASCII
    // (the patch channel mangles escapes); the words are not copy, so they are not in the ARB files.
    private val EGP: String = String(Character.toChars(0x062C)) + "." + String(Character.toChars(0x0645))
    private val DASH: String = String(Character.toChars(0x2014))

    /**
     * Flutter's `formatEgp` (`packages/edmn_core/lib/src/money/money.dart:20-39`): whole pounds grouped in threes, a
     * fraction only when there are piastres (one digit on a ten-piastre step, two otherwise, and `fixed` always two), the
     * currency word after the number in Arabic and `EGP` before it in English.
     */
    fun egp(piastres: Int?, languageCode: String = AzmnLocale.languageCode, fixed: Boolean = false): String {
        if (piastres == null) return DASH
        val negative = piastres < 0
        val absolute = kotlin.math.abs(piastres.toLong())
        val whole = absolute / 100
        val cents = (absolute % 100).toInt()
        val fraction = when {
            fixed -> "." + cents.toString().padStart(2, '0')
            cents == 0 -> ""
            cents % 10 == 0 -> "." + (cents / 10).toString()
            else -> "." + cents.toString().padStart(2, '0')
        }
        val sign = if (negative) "-" else ""
        val number = "$sign${group(whole)}$fraction"
        return if (languageCode == "en") "EGP $number" else "$number $EGP"
    }

    private fun group(value: Long): String {
        val digits = value.toString()
        if (digits.length <= 3) return digits
        val out = StringBuilder()
        var count = 0
        for (index in digits.lastIndex downTo 0) {
            out.append(digits[index])
            count++
            if (count % 3 == 0 && index != 0) out.append(',')
        }
        return out.reverse().toString()
    }
}
