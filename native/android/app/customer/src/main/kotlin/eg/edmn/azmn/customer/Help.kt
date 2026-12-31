package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.sizeIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.clickable
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle

/**
 * HELP-01: the «؟» that explains a screen, or one thing on it, in plain words. The text is the ARB's `<key>Help`
 * (`R.string.<key>_help`); `tests/unit/native-help-coverage.test.ts` fails when a screen names a key that has none.
 */
@Composable
fun AzmnHelpButton(help: String, modifier: Modifier = Modifier) {
    var open by remember { mutableStateOf(false) }
    val label = stringResource(R.string.help_button)
    Box(
        modifier
            .sizeIn(minWidth = 48.dp, minHeight = 48.dp)
            .semantics {
                contentDescription = label
                role = Role.Button
            }
            .clickable { open = true },
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = AzmnIcons.glyph(AzmnIcons.HelpOutlineRounded),
            style = TextStyle(
                fontFamily = AzmnIcons.fontFamily,
                fontSize = with(LocalDensity.current) { 22.dp.toSp() },
                color = AzmnColors.primary,
            ),
        )
    }
    if (open) {
        AlertDialog(
            onDismissRequest = { open = false },
            title = { Text(stringResource(R.string.help_title)) },
            text = {
                Text(
                    help,
                    style = AzmnType.body.toTextStyle(),
                    color = AzmnColors.textPrimary,
                    modifier = Modifier.verticalScroll(rememberScrollState()),
                )
            },
            confirmButton = {
                TextButton(onClick = { open = false }) { Text(stringResource(R.string.help_got_it)) }
            },
        )
    }
}
