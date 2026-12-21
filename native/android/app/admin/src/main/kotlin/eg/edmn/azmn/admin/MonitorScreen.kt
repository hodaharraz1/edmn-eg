package eg.edmn.azmn.admin

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * One list screen for every queue: the spec decides the title, the tabs, the search field and whether a row opens a
 * detail. A tab switch clears the rows before the new answer arrives, so the previous tab's rows are never shown under
 * the new tab's name (the Flutter screen's generation counter does the same job).
 */
@Composable
fun MonitorScreen(model: AdminModel, spec: MonitorSpec?, onBack: () -> Unit) {
    if (spec == null) {
        AdminScreen(title = "", onBack = onBack) { AdminEmpty() }
        return
    }
    val scope = rememberCoroutineScope()
    val tab = remember(spec.id) { mutableStateOf(spec.tabs.first().key) }
    val query = remember(spec.id) { mutableStateOf("") }
    val rows = remember(spec.id) { mutableStateOf<List<MonitorRow>>(emptyList()) }
    val nextPage = remember(spec.id) { mutableStateOf<Int?>(null) }
    val loading = remember(spec.id) { mutableStateOf(true) }
    val loadingMore = remember(spec.id) { mutableStateOf(false) }
    val failure = remember(spec.id) { mutableStateOf<AdminFailure?>(null) }
    val attempt = remember(spec.id) { mutableStateOf(0) }

    LaunchedEffect(spec.id, tab.value, attempt.value) {
        loading.value = true
        failure.value = null
        rows.value = emptyList()
        nextPage.value = null
        try {
            val page = model.gateway.monitor(spec.id, tab.value, query.value.trim(), 1)
            rows.value = page.rows
            nextPage.value = page.nextPage
        } catch (e: AdminFailure) {
            failure.value = e
            model.onRefusal(e)
        } catch (e: Exception) {
            failure.value = AdminFailure(null, e.message)
        } finally {
            loading.value = false
        }
    }

    AdminScreen(
        title = stringResource(spec.titleRes),
        onBack = onBack,
        // `monitoring_screens.dart:470` - `ListView(padding: EdgeInsetsDirectional.all(EdmnSpacing.sm))`: the 12 goes
        // into the list below, so it sits inside the scroll instead of clipping at the frame.
        contentPadding = PaddingValues(0.dp),
    ) {
        Column(Modifier.fillMaxSize()) {
            if (spec.tabs.size > 1) {
                Row(
                    // `monitoring_screens.dart:432` - the tab strip is a horizontal `SingleChildScrollView` with
                    // `padding: EdgeInsetsDirectional.fromSTEB(EdmnSpacing.sm, EdmnSpacing.xs, EdmnSpacing.sm, 0)`.
                    modifier = Modifier
                        .horizontalScroll(rememberScrollState())
                        .padding(start = AzmnSpacing.sm, top = AzmnSpacing.xs, end = AzmnSpacing.sm),
                    horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                ) {
                    for (choice in spec.tabs) {
                        AdminChip(
                            labelRes = choice.labelRes,
                            literal = choice.literal,
                            selected = tab.value == choice.key,
                            onClick = { tab.value = choice.key },
                        )
                    }
                }
            }
            if (spec.searchHintRes != null) {
                // `monitoring_screens.dart:452` - the same `fromSTEB(sm, xs, sm, 0)` on the search row.
                Row(
                    modifier = Modifier.padding(start = AzmnSpacing.sm, top = AzmnSpacing.xs, end = AzmnSpacing.sm),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(Modifier.weight(1f)) {
                        AdminTextField(
                            value = query.value,
                            onValueChange = { query.value = it },
                            labelRes = spec.searchHintRes,
                            ltr = true,
                        )
                    }
                    Spacer(Modifier.width(AzmnSpacing.xs))
                    AdminButton(R.string.admin_search, onClick = { attempt.value += 1 })
                }
            }
            // The notice, the states and the rows all live in the one scrolling list, the way the Flutter screen draws
            // them inside its ListView: the notice scrolls away with the rows instead of staying pinned above them.
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
                contentPadding = PaddingValues(
                    start = AzmnSpacing.sm,
                    top = AzmnSpacing.sm,
                    end = AzmnSpacing.sm,
                    bottom = AzmnSpacing.xxl,
                ),
            ) {
                item { AdminNotice(R.string.admin_decisions_on_web, Tone.info) }
                when {
                    loading.value -> item { AdminLoading() }
                    // A failed next page keeps the rows already on screen, exactly like the Flutter screen: the error
                    // is only drawn when there is nothing to show.
                    failure.value != null && rows.value.isEmpty() -> item { AdminError(failure.value) { attempt.value += 1 } }
                    rows.value.isEmpty() -> item { AdminEmpty() }
                    else -> {
                        items(rows.value, key = { it.id }) { row ->
                            MonitorRowCard(row, opensDetail = spec.hasDetail) {
                                model.push(AdminRoute.Detail(kind = spec.id, id = row.detailId ?: row.id))
                            }
                        }
                        if (nextPage.value != null) {
                            item {
                                // NPAR-LOADMORE-01 (parity for FIX-LOADMORE-01): a failed next page used to be silent,
                                // because the full-screen error only draws while the list is empty. The rows stay and
                                // the failure is reported here instead.
                                Column {
                                    failure.value?.let { AdminError(it) { failure.value = null } }
                                    AdminButton(
                                        textRes = R.string.admin_load_more,
                                        primary = false,
                                        enabled = !loadingMore.value,
                                        onClick = {
                                            val page = nextPage.value
                                            if (page != null) {
                                                loadingMore.value = true
                                                failure.value = null
                                                scope.launch {
                                                    try {
                                                        val more = model.gateway.monitor(spec.id, tab.value, query.value.trim(), page)
                                                        rows.value = rows.value + more.rows
                                                        nextPage.value = more.nextPage
                                                    } catch (e: AdminFailure) {
                                                        failure.value = e
                                                    } finally {
                                                        loadingMore.value = false
                                                    }
                                                }
                                            }
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * NPAR-COUPONTYPE-01 (parity for FIX-COUPONTYPE-01): coupon rows arrive with a discount-type token instead of display
 * copy, so the row turns it into the localized label here rather than in the gateway.
 *
 * MONITOR-CODES-01: the same for every other code a monitor row carries - an audit action, who did it, why a buyer
 * disputed, the carrier. The gateway has no Context, so the card resolves the token; a token the app has no sentence for
 * is shown as it is, which is what a name or a number needs.
 */
@Composable
private fun codeLabel(raw: String): String = when {
    raw == "FIXED" -> stringResource(R.string.type_fixed)
    raw == "FREE_SHIPPING" -> stringResource(R.string.type_free_shipping)
    raw.startsWith("PERCENT:") -> stringResource(R.string.discount_percent_label, raw.removePrefix("PERCENT:").substringBefore('.').toIntOrNull() ?: 0)
    else -> auditActorLabel(raw)?.let { stringResource(it) }
        ?: disputeKindLabel(raw).takeIf { it != R.string.admin_code_unknown }?.let { stringResource(it) }
        ?: adminEntityLabel(raw).takeIf { it != R.string.admin_code_unknown }?.let { stringResource(it) }
        ?: auditChannelLabel(raw).takeIf { it != R.string.admin_code_unknown }?.let { stringResource(it) }
        ?: disputeReasonLabel(raw).takeIf { it != R.string.admin_code_unknown }?.let { stringResource(it) }
        ?: carrierLabel(raw).takeIf { it != R.string.admin_code_unknown }?.let { stringResource(it) }
        ?: raw
}

@Composable
private fun MonitorRowCard(row: MonitorRow, opensDetail: Boolean, onClick: () -> Unit) {
    AdminCard(onClick = if (opensDetail) onClick else null) {
        Column(Modifier.fillMaxWidth()) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = when {
                        row.titleRes != 0 -> stringResource(row.titleRes)
                        // ADMIN-CODES-01: a code this build has no sentence for is shown as itself.
                        row.unknownCode != null -> stringResource(R.string.admin_code_unknown_with, row.unknownCode)
                        else -> row.title
                    },
                    style = AzmnType.bodyStrong.textStyle(),
                    color = AzmnColors.textPrimary,
                    modifier = Modifier.weight(1f),
                )
                AdminStatusChip(code = row.status, labelRes = auditActorLabel(row.status) ?: adminStatus(row.status).first)
            }
            // Each token is a code the server sent, separated by SEP; the card turns each one into its label.
            val subtitle = row.subtitle?.split(" $SEP ")?.map { codeLabel(it) }?.joinToString(" $SEP ")
            if (!subtitle.isNullOrBlank()) {
                Text(subtitle, style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                val at = row.at
                if (at != null) {
                    Text(formatDate(at), style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
                }
                val badge = row.badge
                if (badge != null) {
                    Spacer(Modifier.width(AzmnSpacing.xs))
                    Text(badgeLabel(badge), style = AzmnType.secondary.textStyle(), color = AzmnColors.primaryDark)
                }
                Spacer(Modifier.weight(1f))
                row.amount?.let { AdminEgp(it, style = AzmnType.bodyStrong.textStyle()) }
            }
        }
    }
}

/** A row's badge as the sentence the app ships; an unknown badge is shown as it is, like a status code. */
@Composable
private fun badgeLabel(badge: String): String = when (badge) {
    "docs-ok" -> stringResource(R.string.admin_docs_complete)
    "docs-missing" -> stringResource(R.string.admin_docs_missing)
    "seller-unconfirmed" -> stringResource(R.string.admin_seller_unconfirmed)
    "mine" -> stringResource(R.string.admin_assigned_to_me)
    else -> badge
}
