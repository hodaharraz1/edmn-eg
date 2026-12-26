package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ListDeals200ResponseItemsInner
import eg.edmn.azmn.core.network.listDeals
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * SERVICES-TAB-01: the services section. A provider (a craftsman, a designer, a tutor, a hall) starts a protected deal
 * here and sends the link; the person who pays opens that link here. Below are the service and deposit deals this
 * account is part of. The money rules are the server's: this page only starts the flows that already exist.
 */
@Composable
fun ServicesHubScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    val signedIn = state.session != null
    var items by remember { mutableStateOf<List<ListDeals200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        loading = true
        failure = null
        try {
            items = state.api.listDeals().items
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loading = false
        }
    }

    LaunchedEffect(signedIn) { if (signedIn) load() else items = emptyList() }

    val done = setOf("COMPLETED", "CANCELLED", "REFUNDED")
    // Open deals first, then the closed ones, each in the server's order.
    val serviceDeals = items
        .filter { it.dealType.value == "SERVICE" || it.dealType.value == "ADVANCE" }
        .sortedBy { done.contains(it.status) }

    fun start(type: String, title: String = "") {
        if (!signedIn) {
            nav.push(Route.Login)
        } else {
            nav.push(Route.Feature("deals", "new-service", mapOf("type" to type, "title" to title)))
        }
    }

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(stringResource(R.string.services_tab), help = stringResource(R.string.services_tab_help))
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            item {
                AzmnCard {
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        Text(stringResource(R.string.services_hub_title), style = AzmnType.section.toTextStyle(), color = AzmnColors.primary)
                        Text(stringResource(R.string.services_hub_body), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                    }
                }
            }
            item {
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    ServiceStep(1, stringResource(R.string.deal_step_hold), Modifier.weight(1f))
                    ServiceStep(2, stringResource(R.string.deal_step_deliver), Modifier.weight(1f))
                    ServiceStep(3, stringResource(R.string.deal_step_release), Modifier.weight(1f))
                }
            }
            item { AnythingSection { type, title -> start(type, title) } }
            item {
                ServiceActionCard(
                    AzmnIcons.HandymanRounded,
                    stringResource(R.string.services_offer_title),
                    stringResource(R.string.services_offer_body),
                    stringResource(R.string.services_offer_help),
                ) { start("SERVICE") }
            }
            item {
                ServiceActionCard(
                    AzmnIcons.PaymentsOutlined,
                    stringResource(R.string.services_advance_title),
                    stringResource(R.string.services_advance_body),
                    stringResource(R.string.services_advance_help),
                ) { start("ADVANCE") }
            }
            item {
                ServiceActionCard(
                    AzmnIcons.ReceiptLongRounded,
                    stringResource(R.string.services_pay_title),
                    stringResource(R.string.services_pay_body),
                    stringResource(R.string.services_pay_help),
                ) {
                    if (!signedIn) nav.push(Route.Login) else nav.push(Route.Feature("deals", "join"))
                }
            }
            item {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { AzmnSectionHeader(stringResource(R.string.services_mine)) }
                    AzmnHelpButton(stringResource(R.string.services_mine_help))
                }
            }
            when {
                !signedIn -> item {
                    AzmnMessageState(
                        title = stringResource(R.string.sign_in_prompt_title),
                        body = stringResource(R.string.sign_in_prompt_body),
                        actionLabel = stringResource(R.string.sign_in),
                        onAction = { nav.push(Route.Login) },
                    )
                }
                loading && items.isEmpty() -> item {
                    Box(Modifier.fillMaxSize().padding(AzmnSpacing.xl), contentAlignment = Alignment.Center) { AzmnLoading() }
                }
                failure != null && items.isEmpty() -> item {
                    AzmnMessageState(
                        title = stringResource(R.string.state_error_title),
                        body = stringResource(errorText(failure)),
                        actionLabel = stringResource(R.string.retry),
                        onAction = { scope.launch { load() } },
                    )
                }
                serviceDeals.isEmpty() -> item {
                    AzmnMessageState(
                        title = stringResource(R.string.services_mine_empty),
                        body = stringResource(R.string.services_mine_empty_body),
                    )
                }
                else -> items(serviceDeals, key = { it.id.toString() }) { summary ->
                    DealRow(summary) {
                        nav.push(Route.Feature("deals", "detail", mapOf("dealId" to summary.id.toString())))
                    }
                }
            }
            item { Spacer(Modifier.height(AzmnSpacing.xl)) }
        }
    }
}

@Composable
private fun ServiceStep(number: Int, label: String, modifier: Modifier) {
    AzmnCard(modifier = modifier) {
        Column {
            Text(number.toString(), style = AzmnType.section.toTextStyle(), color = AzmnColors.primary)
            Text(label, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
        }
    }
}

/**
 * SERVICES-ANY-01: everyday things people pay upfront for, each one a protected deal of the kind that fits it. A kind
 * only picks the deal type and the form's starting title; the server's rules for that type are unchanged.
 */
private val anythingKinds: List<Pair<Int, String>> = listOf(
    R.string.services_kind_apartment to "ADVANCE",
    R.string.services_kind_car to "ADVANCE",
    R.string.services_kind_hall to "ADVANCE",
    R.string.services_kind_furniture to "ADVANCE",
    R.string.services_kind_trip to "ADVANCE",
    R.string.services_kind_handyman to "SERVICE",
    R.string.services_kind_lessons to "SERVICE",
    R.string.services_kind_online to "SERVICE",
    R.string.services_kind_other to "ADVANCE",
)

@Composable
private fun AnythingSection(onPick: (type: String, title: String) -> Unit) {
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            Text(
                stringResource(R.string.services_anything_title),
                style = AzmnType.body.toTextStyle().copy(fontWeight = androidx.compose.ui.text.font.FontWeight.W700),
                color = AzmnColors.textPrimary,
            )
            Text(stringResource(R.string.services_anything_body), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            anythingKinds.chunked(2).forEach { row ->
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    row.forEach { (label, type) ->
                        val text = stringResource(label)
                        Box(
                            Modifier
                                .weight(1f)
                                .height(44.dp)
                                .clip(RoundedCornerShape(AzmnRadii.button))
                                .background(AzmnColors.primary.copy(alpha = 0.08f))
                                .clickable { onPick(type, if (label == R.string.services_kind_other) "" else text) },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(text, style = AzmnType.button.toTextStyle(), color = AzmnColors.primary, maxLines = 1)
                        }
                    }
                    if (row.size == 1) Spacer(Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun ServiceActionCard(glyph: Int, title: String, body: String, help: String, onClick: () -> Unit) {
    AzmnCard {
        Row(verticalAlignment = Alignment.Top) {
            Row(
                Modifier.weight(1f).clickable(onClick = onClick),
                horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
                verticalAlignment = Alignment.Top,
            ) {
                Box(
                    Modifier.size(44.dp).clip(CircleShape).background(AzmnColors.primary.copy(alpha = 0.1f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = AzmnIcons.glyph(glyph),
                        style = TextStyle(
                            fontFamily = AzmnIcons.fontFamily,
                            fontSize = with(LocalDensity.current) { 26.dp.toSp() },
                            color = AzmnColors.primary,
                        ),
                    )
                }
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(title, style = AzmnType.body.toTextStyle().copy(fontWeight = androidx.compose.ui.text.font.FontWeight.W700), color = AzmnColors.textPrimary)
                    Text(body, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                }
            }
            AzmnHelpButton(help)
        }
    }
}
