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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import kotlinx.coroutines.launch

/**
 * One detail screen for every entity: the gateway assembles the sections (summary, checklist, documents, trail, messages,
 * shipment), and this draws them in order. The two write actions the mobile console owns live here - assigning a dispute
 * and replying to a ticket - and both retry through the step-up gate when the server asks for a fresh code.
 */
@Composable
fun DetailScreen(model: AdminModel, kind: String, id: String, onBack: () -> Unit) {
    val scope = rememberCoroutineScope()
    val reload = remember { mutableStateOf(0) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val doneRes = remember { mutableStateOf(0) }
    val pending = remember { mutableStateOf<(() -> Unit)?>(null) }
    val pendingConfirm = remember { mutableStateOf<ConfirmRequest?>(null) }

    fun perform(done: Int, action: suspend () -> Unit) {
        failure.value = null
        scope.launch {
            try {
                action()
                doneRes.value = done
                pending.value = null
                reload.value += 1
            } catch (e: AdminFailure) {
                if (e.code == "step_up_required") {
                    pending.value = { perform(done, action) }
                } else {
                    failure.value = e
                    model.onRefusal(e)
                }
            } catch (e: Exception) {
                failure.value = AdminFailure(null, e.message)
            }
        }
    }

    /** ADMIN-CONFIRM-01: every action below asks first; the request keeps the action until the reviewer says yes. */
    fun confirm(confirmation: AdminConfirmation, action: () -> Unit) {
        pendingConfirm.value = ConfirmRequest(confirmation, action)
    }

    AdminScreen(
        // ADMIN-CODES-01: a kind this build does not know shows the kind itself rather than another screen's title.
        title = titleFor(kind).let { if (it != 0) stringResource(it) else kind },
        onBack = onBack,
        // `detail_screens.dart:82,85` - both `ListView`s use `EdgeInsetsDirectional.all(EdmnSpacing.sm)`, inside the
        // scroll, so the frame adds nothing and the list carries the 12.
        contentPadding = PaddingValues(0.dp),
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            contentPadding = PaddingValues(
                start = AzmnSpacing.sm,
                top = AzmnSpacing.sm,
                end = AzmnSpacing.sm,
                bottom = AzmnSpacing.xxl,
            ),
        ) {
            item {
                LoadOnce(listOf(kind, id, reload.value.toString()), { model.gateway.detail(kind, id) }, keepOnFailure = true) { detail ->
                    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
                        AdminCard {
                            Row(Modifier.fillMaxWidth()) {
                                Spacer(Modifier.weight(1f))
                                AdminStatusChip(code = detail.status)
                            }
                        }
                        detail.noticeRes?.let { AdminNotice(it, Tone.warning) }
                        for (section in detail.sections) AdminSectionView(section)
                    }
                }
            }
            if (doneRes.value != 0) {
                item { AdminNotice(doneRes.value, Tone.success) }
            }
            failure.value?.let { item { AdminError(it) { failure.value = null } } }
            if (kind == "disputes") {
                item { DisputeActions(model, id, { c, a -> confirm(c, a) }) { done, action -> perform(done, action) } }
            }
            if (kind == "support") {
                item { SupportReply(model, id, { c, a -> confirm(c, a) }) { done, action -> perform(done, action) } }
            }
            item { AdminConfirmHost(pendingConfirm.value) { pendingConfirm.value = null } }
            item { StepUpGate(model, pending.value) { pending.value = null } }
        }
    }
}

private fun titleFor(kind: String): Int = when (kind) {
    "sellers" -> R.string.admin_seller_applications
    "identity" -> R.string.admin_identity_reviews
    "orders" -> R.string.admin_orders
    "deals" -> R.string.admin_deals
    "disputes" -> R.string.admin_disputes
    "returns" -> R.string.admin_returns
    "customers" -> R.string.admin_customers
    "support" -> R.string.admin_support_inbox
    "coupons" -> R.string.admin_usage_report
    else -> 0
}

/** Assign a dispute to a colleague, or leave a note on it: the two actions the console allows on a dispute. */
@Composable
private fun DisputeActions(
    model: AdminModel,
    disputeId: String,
    confirm: (AdminConfirmation, () -> Unit) -> Unit,
    perform: (Int, suspend () -> Unit) -> Unit,
) {
    val assignee = remember { mutableStateOf<String?>(null) }
    val note = remember { mutableStateOf("") }
    LoadOnce("assignees-$disputeId", { model.gateway.assignees() }) { people ->
        val meLabel = stringResource(R.string.admin_me)
        AdminCard {
            Column(Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.admin_assign_to), style = AzmnType.section.textStyle(), color = AzmnColors.textPrimary)
                Spacer(Modifier.height(AzmnSpacing.xs))
                Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                    for (person in people) {
                        AdminChip(
                            labelRes = 0,
                            literal = if (person.isMe) meLabel else (person.name ?: person.id),
                            selected = assignee.value == person.id,
                            onClick = { assignee.value = person.id },
                        )
                    }
                }
                Spacer(Modifier.height(AzmnSpacing.xs))
                AdminButton(
                    textRes = R.string.admin_assign,
                    enabled = assignee.value != null && !model.busy,
                    onClick = {
                        val chosen = assignee.value
                        if (chosen != null) {
                            val name = people.firstOrNull { it.id == chosen }
                                ?.let { if (it.isMe) meLabel else (it.name ?: it.id) }
                                ?: chosen
                            confirm(AdminConfirmations.assign(name)) {
                                perform(R.string.admin_assigned) {
                                    model.write("dispute.assign:$disputeId:$chosen") { key ->
                                        model.gateway.assignDispute(disputeId, chosen, key)
                                    }
                                }
                            }
                        }
                    },
                )
                Spacer(Modifier.height(AzmnSpacing.md))
                AdminTextField(
                    value = note.value,
                    onValueChange = { note.value = it.take(AdminLimits.LONG_TEXT_MAX) },
                    labelRes = R.string.admin_note_hint,
                    singleLine = false,
                )
                Spacer(Modifier.height(AzmnSpacing.xs))
                AdminButton(
                    textRes = R.string.admin_add_note,
                    primary = false,
                    enabled = AdminLimits.longEnough(note.value, AdminLimits.MESSAGE_MIN) && !model.busy,
                    onClick = {
                        val body = note.value.trim()
                        confirm(AdminConfirmations.note) {
                            perform(R.string.admin_note_added) {
                                model.write("dispute.note:$disputeId:$body") { key ->
                                    model.gateway.addDisputeNote(disputeId, body, key)
                                }
                            }
                        }
                    },
                )
            }
        }
    }
}

/** Reply to a support ticket from the phone; the reply reopens a closed ticket, as the Flutter screen says it does. */
@Composable
private fun SupportReply(
    model: AdminModel,
    ticketId: String,
    confirm: (AdminConfirmation, () -> Unit) -> Unit,
    perform: (Int, suspend () -> Unit) -> Unit,
) {
    val body = remember { mutableStateOf("") }
    AdminCard {
        Column(Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.admin_reply), style = AzmnType.section.textStyle(), color = AzmnColors.textPrimary)
            Text(stringResource(R.string.reply_reopens_ticket), style = AzmnType.caption.textStyle(), color = AzmnColors.textSecondary)
            Spacer(Modifier.height(AzmnSpacing.xs))
            AdminTextField(
                value = body.value,
                onValueChange = { body.value = it.take(AdminLimits.LONG_TEXT_MAX) },
                labelRes = R.string.admin_reply_hint,
                singleLine = false,
            )
            Spacer(Modifier.height(AzmnSpacing.xs))
            AdminButton(
                textRes = R.string.admin_reply_send,
                enabled = AdminLimits.longEnough(body.value, AdminLimits.MESSAGE_MIN) && !model.busy,
                onClick = {
                    val text = body.value.trim()
                    confirm(AdminConfirmations.reply) {
                        perform(R.string.admin_reply_sent) {
                            model.write("support.reply:$ticketId:$text") { key ->
                                model.gateway.replySupportTicket(ticketId, text, key)
                            }
                        }
                    }
                },
            )
        }
    }
}
