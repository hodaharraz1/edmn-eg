package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnDate
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSkeletonList
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.apis.SupportApi
import eg.edmn.azmn.core.network.api.models.GetSupportTicket200Response
import eg.edmn.azmn.core.network.api.models.ListSupportTickets200ResponseItemsInner
import eg.edmn.azmn.core.network.openSupportTicket
import eg.edmn.azmn.core.network.replySupportTicket
import eg.edmn.azmn.core.network.supportTicket
import eg.edmn.azmn.core.network.supportTickets
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch
import java.util.UUID

/** The ticket's status word. A status this build does not know keeps the server's own code. */
@Composable
private fun ticketStatusWord(status: String): String = when (status.uppercase()) {
    "OPEN" -> stringResource(R.string.ticket_open)
    "IN_PROGRESS" -> stringResource(R.string.ticket_in_progress)
    "WAITING_CUSTOMER", "WAITING_YOU" -> stringResource(R.string.ticket_waiting_you)
    "WAITING_SELLER" -> stringResource(R.string.ticket_waiting_seller)
    "RESOLVED" -> stringResource(R.string.ticket_resolved)
    "CLOSED" -> stringResource(R.string.ticket_closed)
    "ESCALATED" -> stringResource(R.string.ticket_escalated)
    else -> status
}

@Composable
private fun ticketTypeWord(type: String): String = when (type.uppercase()) {
    "ORDER" -> stringResource(R.string.ticket_type_order)
    "PAYMENT" -> stringResource(R.string.ticket_type_payment)
    "SHIPPING" -> stringResource(R.string.ticket_type_shipping)
    "RETURN" -> stringResource(R.string.ticket_type_return)
    "PRODUCT" -> stringResource(R.string.ticket_type_product)
    "SELLER" -> stringResource(R.string.ticket_type_seller_finance)
    "ACCOUNT" -> stringResource(R.string.ticket_type_account)
    else -> type
}

/** The tickets this account opened, and the form that opens a new one. */
@Composable
fun SupportTicketsScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<ListSupportTickets200ResponseItemsInner>?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    var writing by remember { mutableStateOf(false) }
    var type by remember { mutableStateOf(SupportApi.TypeOpenSupportTicket.ORDER) }
    var subject by remember { mutableStateOf("") }
    var body by remember { mutableStateOf("") }
    // One key per ticket: a retry after a lost response must not open a second ticket.
    val ticketIntent = remember { MoneyIntent() }

    suspend fun load() {
        failure = null
        try {
            items = state.api.supportTickets().items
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
            ScreenTitle(stringResource(R.string.my_tickets), help = stringResource(R.string.my_tickets_help))
        }
        val current = items
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> AzmnSkeletonList()
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                AzmnNotice(message = stringResource(R.string.support_intro), tone = AzmnTone.Info)
                if (writing) {
                    AzmnCard {
                        AzmnSectionHeader(stringResource(R.string.new_ticket))
                        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                            SupportApi.TypeOpenSupportTicket.entries
                                .filter { it != SupportApi.TypeOpenSupportTicket.EXTERNAL_DEAL }
                                .forEach { option ->
                                    Text(
                                        ticketTypeWord(option.value),
                                        style = AzmnType.caption.toTextStyle(),
                                        color = if (option == type) AzmnColors.primary else AzmnColors.textSecondary,
                                        modifier = Modifier
                                            .clickable { type = option }
                                            .padding(end = AzmnSpacing.xs),
                                    )
                                }
                        }
                        Spacer(Modifier.height(AzmnSpacing.xs))
                        AzmnField(
                            value = subject,
                            onValueChange = { subject = it },
                            label = stringResource(R.string.ticket_subject),
                        )
                        Spacer(Modifier.height(AzmnSpacing.xs))
                        AzmnField(
                            value = body,
                            onValueChange = { body = it },
                            label = stringResource(R.string.ticket_body),
                            singleLine = false,
                        )
                        Spacer(Modifier.height(AzmnSpacing.xs))
                        Text(
                            stringResource(R.string.ticket_privacy_note),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                        Spacer(Modifier.height(AzmnSpacing.sm))
                        AzmnPrimaryButton(
                            label = stringResource(R.string.send_ticket),
                            modifier = Modifier.fillMaxWidth(),
                            loading = busy,
                            enabled = !busy && subject.trim().length >= 5 && body.trim().length >= 10,
                            onClick = {
                                busy = true
                                notice = null
                                scope.launch {
                                    try {
                                        state.api.openSupportTicket(
                                            type,
                                            subject.trim(),
                                            body.trim(),
                                            idempotencyKey = ticketIntent.key,
                                        )
                                        ticketIntent.onSuccess()
                                        notice = R.string.ticket_sent
                                        writing = false
                                        subject = ""
                                        body = ""
                                        load()
                                    } catch (refused: AuthFailure) {
                                        ticketIntent.onFailure(refused.code)
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        ticketIntent.onFailure("network")
                                        notice = R.string.error_network
                                    } finally {
                                        busy = false
                                    }
                                }
                            },
                        )
                    }
                } else {
                    AzmnPrimaryButton(
                        label = stringResource(R.string.new_ticket),
                        modifier = Modifier.fillMaxWidth(),
                        onClick = { writing = true },
                    )
                }
                current.forEach { ticket ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(AzmnRadii.card))
                            .background(AzmnColors.surface)
                            .clickable {
                                nav.push(Route.Feature("support", "ticket", mapOf("ticketId" to ticket.id.toString())))
                            }
                            .padding(AzmnSpacing.md),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(
                                ticket.subject,
                                style = AzmnType.bodyStrong.toTextStyle(),
                                color = AzmnColors.textPrimary,
                            )
                            Text(
                                ticket.number + " - " + ticketTypeWord(ticket.type),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                        }
                        AzmnStatusChip(label = ticketStatusWord(ticket.status), tone = AzmnTone.Info)
                    }
                }
            }
        }
    }
}

/** One ticket: the conversation, the reply box, and the note that a reply reopens it. */
@Composable
fun SupportTicketScreen(state: AppState, nav: AzmnNavigator, ticketId: String) {
    val scope = rememberCoroutineScope()
    val id = remember(ticketId) { runCatching { UUID.fromString(ticketId) }.getOrNull() }
    var ticket by remember { mutableStateOf<GetSupportTicket200Response?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    var reply by remember { mutableStateOf("") }
    // One key per reply: a retry after a lost response must not post the same reply twice.
    val replyIntent = remember { MoneyIntent() }

    suspend fun load() {
        if (id == null) {
            failure = "not_found"
            return
        }
        failure = null
        try {
            ticket = state.api.supportTicket(id)
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(ticketId) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.ticket_title), help = stringResource(R.string.ticket_title_help))
        }
        val current = ticket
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
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                AzmnCard {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            current.subject,
                            style = AzmnType.cardTitle.toTextStyle(),
                            color = AzmnColors.textPrimary,
                            modifier = Modifier.weight(1f),
                        )
                        AzmnStatusChip(label = ticketStatusWord(current.status), tone = AzmnTone.Info)
                    }
                    AzmnKeyValue(stringResource(R.string.ticket_type), ticketTypeWord(current.type))
                    AzmnKeyValue(stringResource(R.string.ticket_title), current.number)
                    Text(
                        AzmnDate.dateTime(current.createdAt.toString()),
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
                current.messages.forEach { message ->
                    AzmnCard {
                        Text(
                            message.body,
                            style = AzmnType.body.toTextStyle(),
                            color = AzmnColors.textPrimary,
                        )
                        Text(
                            AzmnDate.dateTime(message.createdAt.toString()),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                }
                if (current.allowedActions.contains(GetSupportTicket200Response.AllowedActions.REPLY)) {
                    AzmnField(
                        value = reply,
                        onValueChange = { reply = it },
                        label = stringResource(R.string.write_reply),
                        singleLine = false,
                    )
                    Text(
                        stringResource(R.string.reply_reopens_ticket),
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                    Spacer(Modifier.height(AzmnSpacing.xs))
                    AzmnPrimaryButton(
                        label = stringResource(R.string.send),
                        modifier = Modifier.fillMaxWidth(),
                        loading = busy,
                        enabled = !busy && reply.trim().length >= 2,
                        onClick = {
                            if (id != null) {
                                busy = true
                                notice = null
                                scope.launch {
                                    try {
                                        state.api.replySupportTicket(id, reply.trim(), replyIntent.key)
                                        replyIntent.onSuccess()
                                        reply = ""
                                        load()
                                    } catch (refused: AuthFailure) {
                                        replyIntent.onFailure(refused.code)
                                        notice = errorText(refused.code)
                                    } catch (_: Exception) {
                                        replyIntent.onFailure("network")
                                        notice = R.string.error_network
                                    } finally {
                                        busy = false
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
