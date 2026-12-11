package eg.edmn.azmn.core.design

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.SnackbarData
import androidx.compose.material3.SnackbarDuration
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.SnackbarVisuals
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp

/**
 * Flutter's snackbar, in the two places that decide how it looks: `showEdmnMessage`
 * (`packages/edmn_design/lib/src/components/states.dart:328-347`) and the `snackBarTheme`
 * (`packages/edmn_design/lib/src/theme.dart:146-153`).
 *
 * What that theme says, token by token: floating behaviour, `EdmnColors.textPrimary` fill, the message in `EdmnType.body`
 * (14/21) and `EdmnColors.onPrimary`, `EdmnRadii.small` (10) corners. The helper adds the error fill
 * (`EdmnColors.error`), an accent action label when one is passed, and `hideCurrentSnackBar()` before `showSnackBar`,
 * so a second message replaces the first instead of queueing behind it. No duration is set anywhere, so Flutter's own
 * default of four seconds applies.
 */
class AzmnSnackbarVisuals(
    override val message: String,
    /** Flutter's `error:` argument: the same snackbar on `EdmnColors.error` instead of `textPrimary`. */
    val error: Boolean = false,
) : SnackbarVisuals {
    override val actionLabel: String? = null
    override val withDismissAction: Boolean = false
    /** Material's `Short` is four seconds, the duration Flutter's `SnackBar` uses by default. */
    override val duration: SnackbarDuration = SnackbarDuration.Short
}

/** Flutter's `hideCurrentSnackBar()` then `showSnackBar`: the newest message wins, never a queue. */
suspend fun SnackbarHostState.showAzmnMessage(message: String, error: Boolean = false) {
    currentSnackbarData?.dismiss()
    showSnackbar(AzmnSnackbarVisuals(message, error))
}

/**
 * The one snackbar host. `AppShell` puts it in its `Scaffold`'s `snackbarHost` slot, which is where Flutter's
 * `ScaffoldMessenger` draws it: above the bottom bar, never under it.
 */
val LocalSnackbarHostState = staticCompositionLocalOf<SnackbarHostState> {
    error("no snackbar host: AppShell provides LocalSnackbarHostState")
}

@Composable
fun AzmnSnackbar(data: SnackbarData, modifier: Modifier = Modifier) {
    val error = (data.visuals as? AzmnSnackbarVisuals)?.error == true
    Box(
        modifier = modifier
            // Flutter's floating snackbar keeps a 15 margin on each side and 10 under it (`snack_bar.dart`,
            // `_snackBarMargin = EdgeInsets.fromLTRB(15, 5, 15, 10)`), which is the margin this keeps.
            .padding(horizontal = 15.dp, vertical = 10.dp)
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.small))
            .background(if (error) AzmnColors.error else AzmnColors.textPrimary)
            // Flutter's content padding is 16 across; the vertical 14 is what its 48-high minimum works out to with the
            // body line height, and it is the padding `AzmnField` already uses for the same reason.
            .padding(horizontal = AzmnSpacing.md, vertical = 14.dp),
    ) {
        Text(
            text = data.visuals.message,
            style = AzmnType.body.toTextStyle(),
            color = AzmnColors.onPrimary,
        )
    }
}
