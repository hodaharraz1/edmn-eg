package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.ReportOrderProblemRequest
import eg.edmn.azmn.core.network.api.models.RequestCancellationRequest
import eg.edmn.azmn.core.network.confirmSellerOrderReceipt
import eg.edmn.azmn.core.network.reportOrderProblem
import eg.edmn.azmn.core.network.requestCancellation
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * What a buyer can say about one seller order: that something is wrong, that they want it cancelled, or that it arrived.
 * The first two ask the store for something and answer with what the server recorded; the third is a fact the server
 * accepts once.
 */
enum class OrderAction { Problem, Cancel, Confirm }

@Composable
fun OrderActionScreen(state: AppState, nav: AzmnNavigator, sellerOrderId: String, action: OrderAction) {
    var note by remember { mutableStateOf("") }
    var notReceived by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var done by remember { mutableStateOf<Int?>(null) }
    // One key per action. Confirming a receipt moves money to the store; a retry must replay, not repeat.
    val problemIntent = remember { MoneyIntent() }
    val cancelIntent = remember { MoneyIntent() }
    val receiptIntent = remember { MoneyIntent() }
    val scope = rememberCoroutineScope()
    val orderId = java.util.UUID.fromString(sellerOrderId)

    val title = when (action) {
        OrderAction.Problem -> R.string.problem_not_received
        OrderAction.Cancel -> R.string.cancel_request
        OrderAction.Confirm -> R.string.confirm_receipt
    }
    val help = when (action) {
        OrderAction.Problem -> R.string.problem_not_received_help
        OrderAction.Cancel -> R.string.cancel_request_help
        OrderAction.Confirm -> R.string.confirm_receipt_help
    }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(title), help = stringResource(help))
        }
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            if (done != null) {
                AzmnNotice(message = stringResource(done!!), tone = AzmnTone.Success)
            }
            when (action) {
                OrderAction.Problem -> {
                    AzmnSectionHeader(title = stringResource(R.string.problem_not_received))
                    Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                        ActionPill(
                            label = stringResource(R.string.dr_not_received),
                            selected = notReceived,
                            modifier = Modifier.weight(1f),
                        ) { notReceived = true }
                        ActionPill(
                            label = stringResource(R.string.problem_product_issue),
                            selected = !notReceived,
                            modifier = Modifier.weight(1f),
                        ) { notReceived = false }
                    }
                    AzmnField(
                        value = note,
                        onValueChange = { note = it },
                        label = stringResource(R.string.problem_description_hint),
                        singleLine = false,
                        maxLength = 2000,
                    )
                    AzmnPrimaryButton(
                        label = stringResource(R.string.send),
                        loading = busy,
                        enabled = note.trim().length >= 10,
                    ) {
                        scope.launch {
                            busy = true
                            failure = null
                            try {
                                state.api.reportOrderProblem(
                                    orderId,
                                    ReportOrderProblemRequest(
                                        kind = if (notReceived) {
                                            ReportOrderProblemRequest.Kind.NOT_RECEIVED
                                        } else {
                                            ReportOrderProblemRequest.Kind.PRODUCT_PROBLEM
                                        },
                                        description = note.trim(),
                                    ),
                                    problemIntent.key,
                                )
                                problemIntent.onSuccess()
                                done = R.string.problem_reported
                            } catch (refused: AuthFailure) {
                                problemIntent.onFailure(refused.code)
                                failure = refused.code ?: "network"
                            } catch (_: Exception) {
                                problemIntent.onFailure("network")
                                failure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
                OrderAction.Cancel -> {
                    AzmnSectionHeader(title = stringResource(R.string.cancel_request))
                    AzmnNotice(message = stringResource(R.string.cancellation_requested), tone = AzmnTone.Info)
                    AzmnField(
                        value = note,
                        onValueChange = { note = it },
                        label = stringResource(R.string.cancellation_reason_hint),
                        singleLine = false,
                        maxLength = 2000,
                    )
                    AzmnPrimaryButton(
                        label = stringResource(R.string.cancel_request),
                        loading = busy,
                        enabled = note.trim().isNotEmpty(),
                    ) {
                        scope.launch {
                            busy = true
                            failure = null
                            try {
                                val answer = state.api.requestCancellation(
                                    orderId,
                                    RequestCancellationRequest(note = note.trim()),
                                    cancelIntent.key,
                                )
                                cancelIntent.onSuccess()
                                done = if (answer.status.value == "CANCELLED") R.string.status_cancelled else R.string.cancellation_requested
                            } catch (refused: AuthFailure) {
                                cancelIntent.onFailure(refused.code)
                                failure = refused.code ?: "network"
                            } catch (_: Exception) {
                                cancelIntent.onFailure("network")
                                failure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
                OrderAction.Confirm -> {
                    AzmnCard {
                        Text(
                            text = stringResource(R.string.confirm_receipt_confirm),
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                    }
                    AzmnPrimaryButton(label = stringResource(R.string.confirm_receipt), loading = busy) {
                        scope.launch {
                            busy = true
                            failure = null
                            try {
                                state.api.confirmSellerOrderReceipt(orderId, receiptIntent.key)
                                receiptIntent.onSuccess()
                                done = R.string.receipt_confirmed
                            } catch (refused: AuthFailure) {
                                receiptIntent.onFailure(refused.code)
                                failure = refused.code ?: "network"
                            } catch (_: Exception) {
                                receiptIntent.onFailure("network")
                                failure = "network"
                            } finally {
                                busy = false
                            }
                        }
                    }
                }
            }
            if (failure != null) {
                AzmnNotice(message = stringResource(errorText(failure)), tone = AzmnTone.Danger)
            }
        }
    }
}

@Composable
private fun ActionPill(label: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    AzmnPrimaryButton(
        label = label,
        modifier = modifier,
        color = if (selected) AzmnColors.primary else AzmnColors.subtle,
        contentColor = if (selected) AzmnColors.onPrimary else AzmnColors.textPrimary,
        onClick = onClick,
    )
}
