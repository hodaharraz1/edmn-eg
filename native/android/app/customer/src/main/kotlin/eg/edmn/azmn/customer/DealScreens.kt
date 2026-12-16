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
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ClaimDealInvitationRequest
import eg.edmn.azmn.core.network.api.models.GetDealDeliveryCode200Response
import eg.edmn.azmn.core.network.api.models.ListDeals200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.ProtectedDeal
import eg.edmn.azmn.core.network.api.models.StartDealPaymentRequest
import eg.edmn.azmn.core.network.cancelDeal
import eg.edmn.azmn.core.network.claimDealInvitation
import eg.edmn.azmn.core.network.confirmDealReceipt
import eg.edmn.azmn.core.network.dealDeliveryCode
import eg.edmn.azmn.core.network.declineDealInvitation
import eg.edmn.azmn.core.network.inviteDealSeller
import eg.edmn.azmn.core.network.listDeals
import eg.edmn.azmn.core.network.markDealShipped
import eg.edmn.azmn.core.network.refreshDealInvitation
import eg.edmn.azmn.core.network.regenerateDealDeliveryCode
import eg.edmn.azmn.core.network.reportDealNotReceived
import eg.edmn.azmn.core.network.revokeDealInvitation
import eg.edmn.azmn.core.network.startDealPayment
import eg.edmn.azmn.core.network.verifyDealDeliveryCode
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * A deal is two people and EDMN in the middle: the money is held, the delivery code proves the handover, and every state
 * change is the server's decision. This file draws the hub, the join screen and the deal itself; the app never moves
 * money, never computes a price and never decides that a step is complete.
 */
@Composable
fun DealsHubScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<ListDeals200ResponseItemsInner>>(emptyList()) }
    var closed by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(true) }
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

    LaunchedEffect(Unit) { load() }

    val done = setOf("COMPLETED", "CANCELLED", "REFUNDED")
    val shown = items.filter { done.contains(it.status) == closed }

    Column(Modifier.fillMaxSize()) {
        ScreenTitle(stringResource(R.string.protected_deal))
        when {
            loading && items.isEmpty() -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            failure != null && items.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            else -> LazyColumn(
                Modifier.fillMaxSize(),
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                item {
                    AzmnCard {
                        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                            Text(stringResource(R.string.protected_deal), style = AzmnType.section.toTextStyle(), color = AzmnColors.primaryDark)
                            Text(stringResource(R.string.deal_hub_body), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        }
                    }
                }
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        HubStep(stringResource(R.string.deal_step_hold), Modifier.weight(1f))
                        HubStep(stringResource(R.string.deal_step_deliver), Modifier.weight(1f))
                        HubStep(stringResource(R.string.deal_step_release), Modifier.weight(1f))
                    }
                }
                item {
                    AzmnPrimaryButton(label = stringResource(R.string.new_deal)) {
                        nav.push(Route.Feature("deals", "new"))
                    }
                }
                item {
                    AzmnSecondaryButton(label = stringResource(R.string.have_invitation), modifier = Modifier.fillMaxWidth()) {
                        nav.push(Route.Feature("deals", "join"))
                    }
                }
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        FilterPill(stringResource(R.string.deals_active), !closed, Modifier.weight(1f)) { closed = false }
                        FilterPill(stringResource(R.string.deals_closed), closed, Modifier.weight(1f)) { closed = true }
                    }
                }
                if (shown.isEmpty()) {
                    item { AzmnMessageState(title = stringResource(R.string.no_deals)) }
                } else {
                    items(shown, key = { it.id.toString() }) { summary ->
                        DealRow(summary) {
                            nav.push(Route.Feature("deals", "detail", mapOf("dealId" to summary.id.toString())))
                        }
                    }
                }
                item { Spacer(Modifier.height(AzmnSpacing.xl)) }
            }
        }
    }
}

@Composable
private fun HubStep(label: String, modifier: Modifier) {
    AzmnCard(modifier = modifier) {
        Text(label, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
    }
}

@Composable
private fun FilterPill(label: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(if (selected) AzmnColors.primary else AzmnColors.subtle)
            .clickable(onClick = onClick)
            .padding(vertical = AzmnSpacing.xs),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            style = AzmnType.secondary.toTextStyle(),
            color = if (selected) AzmnColors.onPrimary else AzmnColors.textPrimary,
        )
    }
}

@Composable
private fun DealRow(summary: ListDeals200ResponseItemsInner, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .clickable(onClick = onClick)
            .padding(AzmnSpacing.md),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(summary.title, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
                Text(
                    text = summary.ref + " - " + stringResource(if (summary.role.value == "BUYER") R.string.deal_role_buyer else R.string.deal_role_seller),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
            AzmnStatusChip(label = stringResource(dealStatusText(summary.status, summary.role.value)), tone = dealStatusTone(summary.status))
        }
        if (summary.totalPiastres != null) {
            Text(AzmnMoney.egp(summary.totalPiastres), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
        }
    }
}

/** The status wording, per side: the same state reads differently to the buyer and to the seller. */
internal fun dealStatusText(status: String, role: String): Int = when (status.uppercase()) {
    "DRAFT" -> R.string.deal_draft
    "INVITED" -> R.string.deal_invited
    "SELLER_JOINED" -> R.string.deal_seller_joined
    "OFFER_PENDING_BUYER" -> if (role == "BUYER") R.string.deal_offer_pending else R.string.deal_awaiting_buyer
    "CHANGE_REQUESTED" -> if (role == "SELLER") R.string.deal_change_requested else R.string.deal_awaiting_seller
    "ACCEPTED", "PAYMENT_PENDING" -> R.string.status_pending_payment
    "PAYMENT_UNDER_REVIEW" -> R.string.status_payment_under_review
    "ACTIVE" -> R.string.deal_funds_held
    "DELIVERED" -> R.string.deal_delivered
    "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING" -> R.string.deal_inspection
    "BUYER_CONFIRMED_RECEIPT", "ENTITLED_AWAITING_RELEASE" -> R.string.deal_awaiting_release
    "COMPLETED" -> R.string.status_completed
    "DISPUTED" -> R.string.dispute_open
    "REFUND_PENDING" -> R.string.refund_in_progress
    "REFUNDED" -> R.string.refund_completed
    "CANCELLED" -> R.string.status_cancelled
    else -> R.string.error_unknown
}

internal fun dealStatusTone(status: String): AzmnTone = when (status.uppercase()) {
    "COMPLETED" -> AzmnTone.Success
    "DISPUTED", "CANCELLED" -> AzmnTone.Danger
    "OFFER_PENDING_BUYER", "CHANGE_REQUESTED", "ACCEPTED", "PAYMENT_PENDING", "PAYMENT_UNDER_REVIEW",
    "DELIVERY_HANDOVER_VERIFIED", "BUYER_CONFIRMATION_PENDING", "REFUND_PENDING",
    -> AzmnTone.Warning
    else -> AzmnTone.Info
}

/** The invited side joins with the code they were sent; the answer is the deal both sides now share. */
@Composable
fun JoinDealScreen(state: AppState, nav: AzmnNavigator, initialToken: String? = null) {
    val scope = rememberCoroutineScope()
    var token by remember { mutableStateOf(initialToken?.trim().orEmpty()) }
    var failure by remember { mutableStateOf<String?>(null) }
    var busy by remember { mutableStateOf(false) }
    // LINK-INVITE-01: an invitation link's token is claimed once on arrival, so the buyer sees the deal instead of an
    // empty field that looks like a dead screen.
    var claimed by remember { mutableStateOf(false) }

    LaunchedEffect(initialToken) {
        val invite = initialToken?.trim().orEmpty()
        if (invite.isEmpty() || claimed) return@LaunchedEffect
        claimed = true
        busy = true
        failure = null
        try {
            val deal = state.api.claimDealInvitation(ClaimDealInvitationRequest(token = invite))
            nav.pop()
            nav.push(Route.Feature("deals", "detail", mapOf("dealId" to deal.id.toString())))
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            busy = false
        }
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.have_invitation))
        }
        Column(Modifier.padding(AzmnSpacing.screen), verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AzmnField(value = token, onValueChange = { token = it }, label = stringResource(R.string.invite_link_hint))
            if (failure != null) {
                Text(stringResource(errorText(failure)), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.error)
            }
            AzmnPrimaryButton(label = stringResource(R.string.join_deal), loading = busy, enabled = token.trim().isNotEmpty()) {
                scope.launch {
                    busy = true
                    failure = null
                    try {
                        val deal = state.api.claimDealInvitation(ClaimDealInvitationRequest(token = token.trim()))
                        nav.pop()
                        nav.push(Route.Feature("deals", "detail", mapOf("dealId" to deal.id.toString())))
                    } catch (refused: AuthFailure) {
                        failure = refused.code ?: "network"
                    } catch (_: Exception) {
                        failure = "network"
                    } finally {
                        busy = false
                    }
                }
            }
        }
    }
}
