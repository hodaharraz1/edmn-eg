package eg.edmn.azmn.admin

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * The menu: the dashboard, then one entry per monitoring screen the profile can open, then the two tools that are not
 * queues (the safety queue and session revocation). The permission only decides whether an entry is drawn; the server
 * refuses the call either way.
 */
@Composable
fun HomeScreen(model: AdminModel) {
    val scope = rememberCoroutineScope()
    val permissions = model.profile?.permissions.orEmpty()
    val specs = monitorSpecs.filter { it.allowedFor(permissions) }

    AdminScreen(
        title = stringResource(R.string.app_name_admin),
        actions = {
            // The button Flutter puts first in this screen's app bar. Its glyph is `Icons.translate` (codepoint 0xE67B,
            // `translate_baseline`) from the Material icon face the app already links, so the two apps draw the same icon
            // in the same place, and a screen reader hears the same word the Flutter tooltip shows.
            val context = LocalContext.current
            val language = AppLanguage.current
            val languageLabel = stringResource(R.string.language)
            val iconSize = with(LocalDensity.current) { AzmnSizes.icon.toSp() }
            Text(
                text = AzmnIcons.glyph(0xE67B),
                style = TextStyle(fontFamily = AzmnIcons.fontFamily, fontSize = iconSize),
                color = AzmnColors.primary,
                modifier = Modifier
                    .clickable {
                        AppLanguage.select(
                            context,
                            if (language == AppLanguage.ENGLISH) AppLanguage.FALLBACK else AppLanguage.ENGLISH,
                        )
                    }
                    .padding(AzmnSpacing.xs)
                    .semantics { contentDescription = languageLabel },
            )
            Text(
                text = stringResource(R.string.sign_out),
                style = AzmnType.secondary.textStyle().copy(fontWeight = androidx.compose.ui.text.font.FontWeight.W700),
                color = AzmnColors.primary,
                modifier = Modifier
                    .clickable { scope.launch { model.signOut() } }
                    .padding(AzmnSpacing.xs),
            )
        },
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            contentPadding = PaddingValues(bottom = AzmnSpacing.xxl),
        ) {
            item {
                AdminCard {
                    Column(Modifier.fillMaxWidth()) {
                        Text(
                            text = model.profile?.fullName.orEmpty(),
                            style = AzmnType.cardTitle.textStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        val email = model.profile?.email
                        if (!email.isNullOrBlank()) {
                            Text(email, style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
                        }
                        Text(
                            text = stringResource(R.string.admin_account),
                            style = AzmnType.caption.textStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                }
            }
            item {
                HomeEntry(R.string.admin_dashboard) { model.push(AdminRoute.Dashboard) }
            }
            items(specs, key = { it.id }) { spec ->
                HomeEntry(spec.titleRes) { model.push(AdminRoute.Monitor(spec.id)) }
            }
            item {
                HomeEntry(R.string.admin_safety_reports) { model.push(AdminRoute.Safety) }
            }
            item {
                HomeEntry(R.string.sign_out_other_devices) { model.push(AdminRoute.RevokeSessions) }
            }
            item {
                HomeEntry(R.string.devices) { model.push(AdminRoute.Sessions) }
            }
            item {
                HomeEntry(R.string.classifieds) { model.push(AdminRoute.Classifieds) }
            }
            item {
                HomeEntry(R.string.legal) { model.openLegal() }
            }
            item { Spacer(Modifier.height(AzmnSpacing.sm)) }
        }
    }
}

@Composable
private fun HomeEntry(titleRes: Int, onClick: () -> Unit) {
    AdminCard(onClick = onClick) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(titleRes),
                style = AzmnType.cardTitle.textStyle(),
                color = AzmnColors.textPrimary,
                modifier = Modifier.weight(1f),
            )
            Text(text = ">", style = AzmnType.cardTitle.textStyle(), color = AzmnColors.disabled)
        }
    }
}
