package eg.edmn.azmn.core.design

import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight

/**
 * The brand's text face.
 *
 * Flutter draws every string in Cairo: `packages/edmn_design/pubspec.yaml` declares the family, ships the five weight
 * files under `packages/edmn_design/fonts/`, and no screen names a font of its own. The native apps drew every string
 * in the system face, which is the widest visual difference the two have.
 *
 * The five files under `res/font` are byte-identical copies of the ones the Flutter package ships: an Android font is a
 * resource, so it cannot be read out of the Flutter package at build time. Compose picks the file whose weight is
 * nearest the weight a style asks for, which is why every weight is declared here rather than only the two the Material
 * styles happen to use.
 */
val AzmnCairo = FontFamily(
    Font(R.font.cairo_regular, FontWeight.W400),
    Font(R.font.cairo_medium, FontWeight.W500),
    Font(R.font.cairo_semibold, FontWeight.W600),
    Font(R.font.cairo_bold, FontWeight.W700),
    Font(R.font.cairo_extrabold, FontWeight.W800),
)
