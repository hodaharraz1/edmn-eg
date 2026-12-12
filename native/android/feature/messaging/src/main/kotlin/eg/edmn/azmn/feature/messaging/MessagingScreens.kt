package eg.edmn.azmn.feature.messaging

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.*
import eg.edmn.azmn.core.network.*
import eg.edmn.azmn.core.network.api.models.GetConversation200Response
import eg.edmn.azmn.core.network.api.models.ListConversations200ResponseItemsInner
import eg.edmn.azmn.core.strings.R
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.UUID

/** Where the chat screens can go. The app owns the graph, so it implements this and the module never names a route. */
interface MessagingNav {
    fun back()
    fun thread(conversationId: String)
    fun openOrder(orderId: String)
    fun openDeal(dealId: String)
    fun openListing(listingId: String)
}

/** What the screens need from the app: the client, the file saver, the foreground flag, and copy by id. */
class MessagingEnv(
    val api: AzmnApi,
    val nav: MessagingNav,
    val foreground: Boolean,
    val save: (name: String, bytes: ByteArray) -> Unit,
    val text: (Int) -> String,
)

/** The inbox: the five tabs, the rows, the unread badge per row, and an honest empty state. */
@Composable
fun MessagingInbox(env: MessagingEnv) {
    var tab by remember { mutableStateOf(InboxTab.All) }
    var items by remember { mutableStateOf<List<ListConversations200ResponseItemsInner>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var failure by remember { mutableStateOf<String?>(null) }
    var reload by remember { mutableIntStateOf(0) }

    LaunchedEffect(tab, reload) {
        loading = true
        failure = null
        try {
            items = env.api.listConversations(tab.filter).items
        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
            failure = refused.code
        } catch (_: Exception) {
            failure = "network"
        }
        loading = false
    }

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        MessagesHeader(title = stringResource(R.string.messages), onBack = null)
        LazyRow(
            contentPadding = PaddingValues(horizontal = AzmnSpacing.screen),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
        ) {
            items(InboxTab.entries) { entry ->
                Text(
                    text = stringResource(entry.labelRes),
                    modifier = Modifier
                        .clip(androidx.compose.foundation.shape.RoundedCornerShape(AzmnRadii.chip))
                        .background(if (tab == entry) AzmnColors.primary else AzmnColors.surface)
                        .clickable { tab = entry }
                        .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
                    style = AzmnType.secondary.toTextStyle(),
                    color = if (tab == entry) AzmnColors.onPrimary else AzmnColors.textPrimary,
                )
            }
        }
        when {
            loading && items.isEmpty() -> AzmnLoading()
            failure != null -> AzmnMessageState(
                title = env.text(R.string.error_network),
                actionLabel = stringResource(R.string.retry),
                onAction = { reload += 1 },
            )
            items.isEmpty() -> AzmnMessageState(
                title = stringResource(R.string.no_messages_yet),
                body = null,
            )
            else -> LazyColumn(
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                items(items, key = { it.id.toString() }) { conversation ->
                    ConversationRow(
                        title = conversation.title.ifEmpty { conversation.otherParty },
                        preview = conversation.preview,
                        whenText = dayOfMessage(conversation.lastMessageAt),
                        unread = conversation.unread,
                        onClick = { env.nav.thread(conversation.id.toString()) },
                    )
                }
            }
        }
    }
}

/**
 * One conversation. It refreshes every ten seconds while the screen is composed and the app is in the foreground, and it
 * moves the seen cursor only when the newest message is actually on screen: reading a thread never marks it read by
 * itself, which is what the Flutter client does too.
 */
@Composable
fun MessagingThread(env: MessagingEnv, conversationId: String) {
    val id = remember(conversationId) { runCatching { UUID.fromString(conversationId) }.getOrNull() }
    if (id == null) {
        AzmnMessageState(title = stringResource(R.string.no_messages_yet))
        return
    }
    var conversation by remember(id) { mutableStateOf<GetConversation200Response?>(null) }
    var failure by remember(id) { mutableStateOf<String?>(null) }
    var text by remember(id) { mutableStateOf("") }
    var outbox = remember(id) { Outbox() }
    var pending by remember(id) { mutableStateOf<Pair<String, String>?>(null) }
    var sendState by remember(id) { mutableStateOf<SendState?>(null) }
    var marked by remember(id) { mutableStateOf<UUID?>(null) }
    var notice by remember(id) { mutableStateOf<String?>(null) }
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()

    suspend fun refresh() {
        try {
            conversation = env.api.conversation(id)
            failure = null
        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
            failure = refused.code
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(id, env.foreground) {
        refresh()
        if (env.foreground) {
            while (true) {
                delay(10_000)
                refresh()
            }
        }
    }

    // The seen cursor moves only for the newest message while it is on screen, on this route, in the foreground.
    val newest = conversation?.messages?.lastOrNull()?.id
    val atBottom by remember { derivedStateOf { !listState.canScrollForward } }
    LaunchedEffect(newest, atBottom, env.foreground) {
        val target = SeenCursor.next(
            routeActive = true,
            foreground = env.foreground && atBottom,
            newestVisible = newest,
            alreadyMarked = marked,
        )
        if (target != null) {
            marked = target
            runCatching { env.api.markConversationSeen(id, target) }
        }
    }

    fun send() {
        val body = text.trim()
        if (body.isEmpty() || conversation?.canWrite != true) return
        val key = outbox.key
        pending = body to key
        sendState = SendState.Sending
        text = ""
        scope.launch {
            try {
                env.api.sendMessage(id, key, body)
                outbox.succeeded()
                pending = null
                sendState = null
                refresh()
            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                outbox.failed()
                sendState = SendState.Failed
                notice = env.text(errorStringIdFor(refused.code))
            }
        }
    }

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        MessagesHeader(
            title = conversation?.title?.ifEmpty { conversation?.otherParty.orEmpty() } ?: stringResource(R.string.messages),
            onBack = env.nav::back,
        )
        if (notice != null) {
            AzmnNotice(message = notice!!, tone = AzmnTone.Danger, modifier = Modifier.padding(horizontal = AzmnSpacing.screen))
        }
        val shown = conversation
        if (shown == null) {
            AzmnLoading()
        } else {
            LazyColumn(
                modifier = Modifier.weight(1f),
                state = listState,
                contentPadding = PaddingValues(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
            ) {
                items(shown.messages, key = { it.id.toString() }) { message ->
                    MessageBubble(
                        body = message.body,
                        mine = message.mine,
                        time = timeOf(message.createdAt),
                        state = null,
                        hidden = message.hidden,
                    )
                    for (attachment in message.attachments) {
                        val name = attachment.mimeType.substringAfterLast('/').let { "attachment.$it" }
                        Text(
                            text = stringResource(R.string.download_pdf) + " (" + attachment.mimeType + ")",
                            modifier = Modifier
                                .clickable {
                                    scope.launch {
                                        try {
                                            val file = env.api.messageAttachment(attachment.fileId)
                                            env.save(name, file.readBytes())
                                            file.delete()
                                        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                            notice = env.text(errorStringIdFor(refused.code))
                                        }
                                    }
                                }
                                .padding(vertical = AzmnSpacing.xxs),
                            style = AzmnType.caption.toTextStyle(),
                            color = AzmnColors.primary,
                        )
                    }
                }
                if (pending != null) {
                    item {
                        MessageBubble(body = pending!!.first, mine = true, time = null, state = sendState, hidden = false)
                    }
                }
            }
            if (shown.canWrite) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(AzmnColors.surface)
                        .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.weight(1f)) {
                        AzmnField(value = text, onValueChange = { text = it }, label = stringResource(R.string.type_message))
                    }
                    Spacer(Modifier.width(AzmnSpacing.xs))
                    AzmnPrimaryButton(
                        label = stringResource(R.string.send),
                        enabled = text.trim().isNotEmpty(),
                        onClick = { send() },
                    )
                }
            } else {
                AzmnNotice(
                    message = stringResource(readOnlyTextRes(shown.readOnlyReason)),
                    tone = AzmnTone.Info,
                    modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
                )
            }
        }
    }
}

/** The failure code as a string resource id, so a callback can read copy without a composable context. */
/**
 * FIX-ERRTEXT-01: the fallback used to be the network line, so a conflict, a validation refusal, an insufficient stock or a
 * status this build cannot read all told the user to check the connection. The list is `errors.dart` in
 * `packages/edmn_design`; `network` is the only code that says that now, and a code this build does not know says the
 * generic line. Each module keeps its own copy because `R.string` belongs to the module that reads it (`core/strings` is
 * resources only), which is the same reason the mapper was already repeated here.
 */
fun errorStringIdFor(code: String?): Int = when (code) {
    "unauthenticated" -> R.string.error_unauthenticated
    "validation_failed", "validation" -> R.string.error_validation
    "forbidden" -> R.string.error_forbidden
    "not_found" -> R.string.error_not_found
    "conflict" -> R.string.error_conflict
    "invalid_state" -> R.string.error_invalid_state
    "insufficient_stock" -> R.string.error_insufficient_stock
    "insufficient_balance" -> R.string.error_insufficient_balance
    "rate_limited" -> R.string.error_rate_limited
    "idempotency_in_progress", "idempotency_key_reused" -> R.string.error_idempotency
    "mfa_required" -> R.string.error_mfa_required
    "step_up_required" -> R.string.error_step_up_required
    "identity_required" -> R.string.error_identity_required
    "seller_required" -> R.string.error_seller_required
    "feature_disabled" -> R.string.error_feature_disabled
    "server_error", "internal_error" -> R.string.error_internal
    "network" -> R.string.error_network
    else -> R.string.error_unknown
}
