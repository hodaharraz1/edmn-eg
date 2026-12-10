package eg.edmn.azmn.core.design

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable

/**
 * The app theme, built only from generated tokens (AzmnColors, AzmnType). No screen declares a colour or a text size:
 * if a value is missing here it belongs in packages/edmn_design/lib/src/tokens.dart, not in a screen.
 */
private val AzmnColorScheme = lightColorScheme(
    primary = AzmnColors.primary,
    onPrimary = AzmnColors.onPrimary,
    primaryContainer = AzmnColors.primaryLight,
    onPrimaryContainer = AzmnColors.textPrimary,
    secondary = AzmnColors.accent,
    onSecondary = AzmnColors.onAccent,
    background = AzmnColors.background,
    onBackground = AzmnColors.textPrimary,
    surface = AzmnColors.surface,
    onSurface = AzmnColors.textPrimary,
    surfaceVariant = AzmnColors.subtle,
    onSurfaceVariant = AzmnColors.textSecondary,
    outline = AzmnColors.border,
    error = AzmnColors.error,
    onError = AzmnColors.onPrimary,
)

// One bridge, not two: the Material typography slots go through the same conversion the screens use, so the family and
// the weight rule cannot drift between them.
private fun AzmnTextStyle.asCompose() = toTextStyle()

private val AzmnTypography = Typography(
    headlineMedium = AzmnType.pageTitle.asCompose(),
    titleLarge = AzmnType.section.asCompose(),
    titleMedium = AzmnType.cardTitle.asCompose(),
    bodyLarge = AzmnType.bodyStrong.asCompose(),
    bodyMedium = AzmnType.body.asCompose(),
    bodySmall = AzmnType.secondary.asCompose(),
    labelLarge = AzmnType.button.asCompose(),
    labelSmall = AzmnType.caption.asCompose(),
)

@Composable
fun AzmnTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = AzmnColorScheme, typography = AzmnTypography, content = content)
}
