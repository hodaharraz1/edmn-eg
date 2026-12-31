package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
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
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.azmnTouchedAmountProblem
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTestMoneyNotice
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.CreateSellerPayoutRequestRequest
import eg.edmn.azmn.core.network.api.models.GetSellerFunds200Response
import eg.edmn.azmn.core.network.api.models.GetSellerPayoutAccount200ResponseAccount
import eg.edmn.azmn.core.network.api.models.ListSellerPayoutRequests200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.PreviewSellerPayoutRequest200Response
import eg.edmn.azmn.core.network.api.models.PreviewSellerPayoutRequestRequest
import eg.edmn.azmn.core.network.cancelSellerPayoutRequest
import eg.edmn.azmn.core.network.createSellerPayoutRequest
import eg.edmn.azmn.core.network.previewSellerPayout
import eg.edmn.azmn.core.network.sellerFunds
import eg.edmn.azmn.core.network.sellerPayoutAccount
import eg.edmn.azmn.core.network.sellerPayoutRequests
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * The store's balance, every bucket the server keeps, and the one number that can actually be withdrawn. Nothing is
 * computed here: the withdrawable figure is the server's, and the block reason is the server's sentence.
 */
@Composable
fun SellerFundsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var funds by remember { mutableStateOf<GetSellerFunds200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }

    suspend fun load() {
        failure = null
        try {
            funds = state.api.sellerFunds()
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.earnings_balance), help = stringResource(R.string.earnings_balance_help))
        }
        val current = funds
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                AzmnCard {
                    Text(
                        stringResource(R.string.available_to_withdraw),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                    Text(
                        AzmnMoney.egp(current.withdrawablePiastres),
                        style = AzmnType.balance.toTextStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    if (current.openPayoutRequests > 0) {
                        Text(
                            stringResource(R.string.open_payouts, current.openPayoutRequests),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                }
                current.blockReasonAr?.let { AzmnNotice(message = it, tone = AzmnTone.Warning) }

                AzmnSectionHeader(stringResource(R.string.balance_breakdown))
                AzmnCard {
                    AzmnKeyValue(stringResource(R.string.funds_pending), AzmnMoney.egp(current.pendingPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_available), AzmnMoney.egp(current.availablePiastres))
                    AzmnKeyValue(stringResource(R.string.funds_held), AzmnMoney.egp(current.heldPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_reserved), AzmnMoney.egp(current.reservedForPayoutPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_debt), AzmnMoney.egp(current.bookedDebtPiastres))
                    AzmnKeyValue(stringResource(R.string.funds_unsecured), AzmnMoney.egp(current.unsecuredClaimsPiastres))
                    AzmnKeyValue(stringResource(R.string.withdrawable), AzmnMoney.egp(current.withdrawablePiastres))
                }
                Text(
                    stringResource(R.string.funds_note),
                    style = AzmnType.secondary.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                AzmnPrimaryButton(
                    label = stringResource(R.string.payout_requests),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = { nav.push(Route.Feature("seller", "payouts")) },
                )
                AzmnSecondaryButton(
                    label = stringResource(R.string.identity_title),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = { nav.push(Route.Feature("seller", "identity")) },
                )
            }
        }
    }
}

/**
 * The payout account, the requests already made, and a new request: the amount is typed in pounds, the server previews
 * what would arrive, and only then is the request sent. The app never divides a payout itself.
 */
@Composable
fun SellerPayoutsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var account by remember { mutableStateOf<GetSellerPayoutAccount200ResponseAccount?>(null) }
    var items by remember { mutableStateOf<List<ListSellerPayoutRequests200ResponseItemsInner>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    var preview by remember { mutableStateOf<PreviewSellerPayoutRequest200Response?>(null) }
    var amountText by remember { mutableStateOf("") }
    var amountTouched by remember { mutableStateOf(false) }
    var clientKey by remember { mutableStateOf(UUID.randomUUID().toString()) }

    suspend fun load() {
        failure = null
        try {
            account = state.api.sellerPayoutAccount().account
            items = state.api.sellerPayoutRequests().items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loaded = true
        }
    }

    LaunchedEffect(Unit) { load() }

    val amount = azmnLatinDigits(amountText).filter { it.isDigit() }.toIntOrNull()?.times(100)
    // NUMBER-FIELDS-01: the amount is required by POST /api/v1/seller/payout-requests (`required: [amountPiastres,
    // clientKey]` in openapi/mobile.v1.json), so an empty or zero field says so instead of only greying the button. The
    // message waits for the first keystroke: a form that has not been touched yet is not an error.
    val amountProblem = azmnTouchedAmountProblem(amountText, amountTouched)

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.payout_requests), help = stringResource(R.string.payout_requests_help))
        }
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            !loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                if (state.config?.realMoneyEnabled == false) {
                    AzmnTestMoneyNotice(stringResource(R.string.payout_test_notice))
                }
                AzmnCard {
                    AzmnSectionHeader(stringResource(R.string.payout_account))
                    val current = account
                    if (current == null) {
                        Text(
                            stringResource(R.string.payout_block_no_account),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                    } else {
                        AzmnKeyValue(current.type, current.label)
                    }
                    Text(
                        stringResource(R.string.payout_account_note),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }

                AzmnCard {
                    AzmnSectionHeader(stringResource(R.string.request_payout))
                    AzmnField(
                        value = amountText,
                        onValueChange = { value ->
                            amountTouched = true
                            amountText = azmnLatinDigits(value).filter { c -> c.isDigit() }
                            preview = null
                        },
                        label = stringResource(R.string.withdrawable),
                        keyboardType = KeyboardType.Number,
                        isError = amountProblem != null,
                        supporting = amountProblem?.let { stringResource(numberProblemLabel(it)) },
                    )
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    val shown = preview
                    if (shown != null) {
                        AzmnKeyValue(stringResource(R.string.payout_net_amount), AzmnMoney.egp(shown.netPiastres))
                        shown.warnings.forEach { warning ->
                            AzmnNotice(message = warning, tone = AzmnTone.Warning)
                        }
                        shown.violations.forEach { violation ->
                            AzmnNotice(message = violation, tone = AzmnTone.Danger)
                        }
                        Text(
                            stringResource(R.string.payout_preview_note),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                        AzmnSecondaryButton(
                            label = stringResource(R.string.payout_net_amount),
                            modifier = Modifier.weight(1f),
                            enabled = amount != null && !busy && amountProblem == null,
                            onClick = {
                                val value = amount ?: return@AzmnSecondaryButton
                                busy = true
                                notice = null
                                scope.launch {
                                    try {
                                        preview = state.api.previewSellerPayout(
                                            PreviewSellerPayoutRequestRequest(value),
                                        )
                                    } catch (refused: AuthFailure) {
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        notice = R.string.error_network
                                    } finally {
                                        busy = false
                                    }
                                }
                            },
                        )
                        AzmnPrimaryButton(
                            label = stringResource(R.string.send_payout_request),
                            modifier = Modifier.weight(1f),
                            loading = busy,
                            enabled = !busy && amount != null && amountProblem == null && shown != null && shown.violations.isEmpty(),
                            onClick = {
                                val value = amount ?: return@AzmnPrimaryButton
                                busy = true
                                notice = null
                                scope.launch {
                                    try {
                                        val result = state.api.createSellerPayoutRequest(
                                            CreateSellerPayoutRequestRequest(value, clientKey),
                                        )
                                        if (result.created) {
                                            notice = R.string.payout_requested
                                            clientKey = UUID.randomUUID().toString()
                                            amountText = ""
                                            preview = null
                                            items = state.api.sellerPayoutRequests().items
                                        } else {
                                            notice = R.string.payout_already_requested
                                        }
                                    } catch (refused: AuthFailure) {
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        notice = R.string.error_network
                                    } finally {
                                        busy = false
                                    }
                                }
                            },
                        )
                    }
                    Text(
                        stringResource(R.string.payout_request_note),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }

                AzmnSectionHeader(stringResource(R.string.payout_history))
                if (items.isEmpty()) {
                    Text(
                        stringResource(R.string.no_payouts),
                        style = AzmnType.body.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                items.forEach { request ->
                    // One key per request: a cancel that already reached the server must not be sent again.
                    val cancelIntent = remember(request.id) { MoneyIntent() }
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                AzmnMoney.egp(request.amountPiastres),
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnStatusChip(
                                label = payoutStatusLabel(request.status)?.let { stringResource(it) } ?: request.status,
                                tone = payoutStatusTone(request.status),
                            )
                        }
                        Text(
                            AzmnDate.dateTime(request.createdAt?.toString()),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        request.reference?.let {
                            Text(it, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                        }
                        request.reasonAr?.let { AzmnNotice(message = it, tone = AzmnTone.Info) }
                        if (request.cancellable) {
                            AzmnSecondaryButton(
                                label = stringResource(R.string.cancel_payout_confirm),
                                modifier = Modifier.fillMaxWidth(),
                                onClick = {
                                    busy = true
                                    scope.launch {
                                        try {
                                            state.api.cancelSellerPayoutRequest(request.id, cancelIntent.key)
                                            cancelIntent.onSuccess()
                                            items = state.api.sellerPayoutRequests().items
                                        } catch (refused: AuthFailure) {
                                            cancelIntent.onFailure(refused.code)
                                            notice = errorText(refused.code)
                                        } catch (_: Exception) {
                                            cancelIntent.onFailure("network")
                                            notice = R.string.error_network
                                        } finally {
                                            busy = false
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
