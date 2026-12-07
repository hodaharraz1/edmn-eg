package eg.edmn.azmn.feature.notifications

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.network.AzmnApi
import eg.edmn.azmn.core.network.api.models.ListNotifications200ResponseItemsInner
import eg.edmn.azmn.core.network.listNotifications
import eg.edmn.azmn.core.network.markNotificationsRead
import kotlinx.coroutines.launch
import java.util.UUID

/** Where a notification can take the user. The app owns the routes, so it implements this. */
interface NotificationsNav {
    fun back()
    fun open(destination: NotificationDestination)
}

/** What the screen needs from the app. */
class NotificationsEnv(
    val api: AzmnApi,
    val nav: NotificationsNav,
    /** The push surface the app reports: a build with no credentials is Unavailable, never an error. */
    val push: PushState,
    /** The app asks for the permission and hands the token over; the module never does either itself. */
    val onEnablePush: (() -> Unit)? = null,
    val text: (Int) -> String,
)

/**
 * The notification centre. Reading a notification changes nothing in an order, a deal or money: it marks the notification
 * read and opens the screen the server's typed target names, and nothing else.
 */
@Composable
fun NotificationsScreen(env: NotificationsEnv) {
    var filter by remember { mutableStateOf(NotificationFilter.All) }
    var items by remember { mutableStateOf<List<ListNotifications200ResponseItemsInner>>(emptyList()) }
    var unread by remember { mutableIntStateOf(0) }
    var nextBefore by remember { mutableStateOf<UUID?>(null) }
    var loading by remember { mutableStateOf(true) }
    var loadingMore by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var reload by remember { mutableIntStateOf(0) }
    var marked by remember { mutableStateOf<Set<String>>(emptySet()) }
    val scope = rememberCoroutineScope()

    suspend fun load(reset: Boolean) {
        if (reset) loading = true else loadingMore = true
        failure = null
        try {
            val answer = env.api.listNotifications(unreadOnly = filter == NotificationFilter.Unread, before = if (reset) null else nextBefore)
            items = if (reset) answer.items else items + answer.items
            unread = answer.unread
            nextBefore = answer.nextBefore
        } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
            failure = refused.code
        } catch (_: Exception) {
            failure = "network"
        }
        loading = false
        loadingMore = false
    }

    LaunchedEffect(filter, reload) { load(reset = true) }

    fun markRead(notification: ListNotifications200ResponseItemsInner) {
        if (notification.read || marked.contains(notification.id.toString())) return
        marked = marked + notification.id.toString()
        scope.launch {
            // A failed mark is not worth a message: the row stays unread and the next load tells the truth.
            runCatching { env.api.markNotificationsRead(listOf(notification.id)) }
            items = items.map { if (it.id == notification.id) it.copy(read = true) else it }
            unread = (unread - 1).coerceAtLeast(0)
        }
    }

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        NotificationsHeader(onBack = env.nav::back)
        if (env.push != PushState.Registered) {
            Column(
                Modifier.padding(
                    start = AzmnSpacing.screen,
                    end = AzmnSpacing.screen,
                    top = AzmnSpacing.xs,
                ),
            ) {
                PushNoticeView(state = env.push, onEnable = env.onEnablePush, onDismiss = null)
            }
        }
        NotificationsCentre(
            filter = filter,
            items = items,
            unread = unread,
            loading = loading,
            loadingMore = loadingMore,
            failure = failure,
            hasMore = nextBefore != null,
            onFilter = { next -> filter = next },
            onOpen = { notification ->
                markRead(notification)
                NotificationRouting.destination(notification.target?.kind?.value, notification.target?.id?.toString())
                    ?.let(env.nav::open)
            },
            onMarkAllRead = {
                val ids = items.filter { !it.read }.map { it.id }
                if (ids.isNotEmpty()) {
                    scope.launch {
                        runCatching { env.api.markNotificationsRead(ids) }
                        reload += 1
                    }
                }
            },
            onMore = { scope.launch { load(reset = false) } },
            onRetry = { reload += 1 },
        )
    }
}
