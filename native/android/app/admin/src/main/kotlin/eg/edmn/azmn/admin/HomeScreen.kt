package eg.edmn.azmn.admin

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * The menu, drawn the way the Flutter home draws it: the profile line, the dashboard, the permission count, one entry per
 * monitoring screen the profile can open, then the two tools that are not queues (the safety queue and session
 * revocation). Every row is a flat row with its Material glyph in front and the chevron Flutter's ListTile puts behind
 * it, not a card. The permission only decides whether an entry is drawn; the server refuses the call either way.
 */
@Composable
fun HomeScreen(model: AdminModel) {
    val scope = rememberCoroutineScope()
    val permissions = model.profile?.permissions.orEmpty()
    val specs = monitorSpecs.filter { it.allowedFor(permissions) }
    // Flutter draws these at 24: the app-bar IconButtons and the ListTile leading icons both sit on the 24pt icon
    // size, which no token carries, so the number is literal here (HOME-2).
    val iconSize = with(LocalDensity.current) { 24.dp.toSp() }

    AdminScreen(
        title = stringResource(R.string.app_name_admin),
        // `home_screen.dart:45` - `ListView(children: ...)` with no padding: the rows carry ListTile's own 16
        // (`HomeRow`, `HomeProfile`), so the frame adds none and the rows stay full-bleed the way Flutter's tiles do.
        contentPadding = PaddingValues(0.dp),
        actions = {
            // The two buttons Flutter puts in this screen's app bar. The glyphs are `Icons.translate` (0xE67B,
            // `translate_baseline`) and `Icons.logout` (0xE3B3, `logout_baseline`) from the Material icon face the app
            // already links, so the two apps draw the same icons in the same places, and a screen reader hears the same
            // words the Flutter tooltips show.
            val language = AppLanguage.current
            val languageLabel = stringResource(R.string.language)
            val signOutLabel = stringResource(R.string.sign_out)
            Text(
                text = AzmnIcons.glyph(0xE67B),
                style = TextStyle(fontFamily = AzmnIcons.fontFamily, fontSize = iconSize),
                color = AzmnColors.primary,
                modifier = Modifier
                    .clickable {
                        AppLanguage.select(
                            if (language == AppLanguage.ENGLISH) AppLanguage.FALLBACK else AppLanguage.ENGLISH,
                        )
                    }
                    .padding(AzmnSpacing.xs)
                    .semantics { contentDescription = languageLabel },
            )
            Text(
                text = AzmnIcons.glyph(0xE3B3),
                style = TextStyle(fontFamily = AzmnIcons.fontFamily, fontSize = iconSize),
                color = AzmnColors.primary,
                modifier = Modifier
                    .clickable { scope.launch { model.signOut() } }
                    .padding(AzmnSpacing.xs)
                    .semantics { contentDescription = signOutLabel },
            )
        },
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(bottom = AzmnSpacing.xxl),
        ) {
            item { HomeProfile(model.profile?.fullName.orEmpty(), model.profile?.email) }
            item { HomeRow(R.string.admin_dashboard, 0xEFA1) { model.push(AdminRoute.Dashboard) } }
            item { HomeCountRow(R.string.permissions, permissions.size, 0xE69A) }
            items(specs, key = { it.id }) { spec ->
                HomeRow(spec.titleRes, monitorGlyph(spec.id)) { model.push(AdminRoute.Monitor(spec.id)) }
            }
            // SAFE-DEALS: the same permissions the server routes ask for (finance.release or deals.view; deals.manage).
            if (permissions.contains("finance.release") || permissions.contains("deals.view")) {
                item { HomeRow(R.string.admin_deal_release_queue_title, 0xF06A4) { model.push(AdminRoute.DealReleaseQueue) } }
            }
            if (permissions.contains("deals.manage")) {
                item { HomeRow(R.string.admin_deal_reports_title, 0xF07B) { model.push(AdminRoute.DealReports) } }
            }
            if (permissions.contains("settings.manage")) {
                item { HomeRow(R.string.admin_safe_deals_settings, 0xE8B8) { model.push(AdminRoute.SafeDealsSettings) } }
            }
            item { HomeRow(R.string.admin_safety_reports, 0xF07B) { model.push(AdminRoute.Safety) } }
            // Flutter's last row, and the only one it draws without a chevron.
            item { HomeRow(R.string.sign_out_other_devices, 0xE4AF, chevron = false) { model.push(AdminRoute.RevokeSessions) } }
            // The three admin-only screens have no Flutter twin, so they keep plain rows until the owner decides on them.
            item { HomeRow(R.string.devices, null) { model.push(AdminRoute.Sessions) } }
            item { HomeRow(R.string.classifieds, null) { model.push(AdminRoute.Classifieds) } }
            item { HomeRow(R.string.legal, null) { model.openLegal() } }
            item { Spacer(Modifier.height(AzmnSpacing.sm)) }
        }
    }
}

/** The profile line: the name in the place Flutter's ListTile title takes, the email under it. */
@Composable
private fun HomeProfile(name: String, email: String?) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = AzmnSpacing.md, vertical = AzmnSpacing.sm),
    ) {
        // Material's titleLarge, the style Flutter's ListTile gives this line: 22sp at weight 400, line height 28.
        // Literal numbers on purpose (HOME-2): no design-system token sits at 22, and the Flutter line is the spec.
        Text(
            name,
            style = AzmnType.body.textStyle().copy(fontSize = 22.sp, lineHeight = 28.sp, fontWeight = FontWeight.W400),
            color = AzmnColors.textPrimary,
        )
        if (!email.isNullOrBlank()) {
            Text(email, style = AzmnType.body.textStyle(), color = AzmnColors.textSecondary)
        }
    }
}

/**
 * One row of the menu: the leading glyph, the title, then the chevron, at Flutter's ListTile height and inset. The glyph
 * is null for a row that has no Flutter twin to copy.
 */
@Composable
private fun HomeRow(titleRes: Int, glyph: Int?, chevron: Boolean = true, onClick: () -> Unit) {
    val iconSize = with(LocalDensity.current) { 24.dp.toSp() }
    val iconStyle = TextStyle(fontFamily = AzmnIcons.fontFamily, fontSize = iconSize)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = AzmnSpacing.md, vertical = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (glyph != null) {
            Text(text = AzmnIcons.glyph(glyph), style = iconStyle, color = AzmnColors.textSecondary)
            Spacer(Modifier.width(AzmnSpacing.md))
        }
        // Material's bodyLarge is 16/400: the design system's cardTitle carries the same size, so only the weight is
        // overridden here, the way Flutter's ListTile draws a row title.
        Text(
            text = stringResource(titleRes),
            style = AzmnType.cardTitle.textStyle().copy(fontWeight = FontWeight.W400),
            color = AzmnColors.textPrimary,
            modifier = Modifier.weight(1f),
        )
        if (chevron) {
            Text(text = AzmnIcons.glyph(0xE15F), style = iconStyle, color = AzmnColors.textSecondary)
        }
    }
}

/** The permission row: the same row, with the count Flutter prints where the chevron would be. */
@Composable
private fun HomeCountRow(titleRes: Int, count: Int, glyph: Int) {
    val iconSize = with(LocalDensity.current) { 24.dp.toSp() }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .padding(horizontal = AzmnSpacing.md, vertical = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            text = AzmnIcons.glyph(glyph),
            style = TextStyle(fontFamily = AzmnIcons.fontFamily, fontSize = iconSize),
            color = AzmnColors.textSecondary,
        )
        Spacer(Modifier.width(AzmnSpacing.md))
        Text(
            text = stringResource(titleRes),
            style = AzmnType.cardTitle.textStyle().copy(fontWeight = FontWeight.W400),
            color = AzmnColors.textPrimary,
            modifier = Modifier.weight(1f),
        )
        Text(text = count.toString(), style = AzmnType.body.textStyle(), color = AzmnColors.textSecondary)
    }
}

/**
 * The glyph a monitoring row leads with, by the name the Material icon face gives it: the same icon Flutter's
 * `monitorSpecs` carries for that queue, read from the face both apps link rather than copied by eye.
 */
private fun monitorGlyph(id: String): Int = when (id) {
    "coupons" -> 0xF184 // local_offer_outlined
    "flash-deals" -> 0xEEDD // bolt_outlined
    "sellers" -> 0xF3EF // storefront_outlined
    "identity" -> 0xEEB8 // badge_outlined
    "orders" -> 0xF18E // local_shipping_outlined
    "deals" -> 0xF06A4 // handshake_outlined
    "disputes" -> 0xF0C0 // gavel_outlined
    "closures" -> 0xF279 // person_off_outlined
    "audit" -> 0xF7EF // history_rounded
    "returns" -> 0xEE99 // assignment_return_outlined
    "cod" -> 0xF18E // local_shipping_outlined
    "customers" -> 0xF26A // people_alt_outlined
    "support" -> 0xF403 // support_agent_outlined
    "alerts" -> 0xF233 // notification_important_outlined
    else -> 0xEFA1 // dashboard_outlined, the one Flutter's own dashboard row uses
}
