package eg.edmn.azmn.feature.notifications

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.*
import eg.edmn.azmn.core.network.api.models.ListNotifications200ResponseItemsInner
import eg.edmn.azmn.core.strings.R
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** The header of the centre. The shell draws no top bar, so the screen owns its own. */
@Composable
fun NotificationsHeader(onBack: (() -> Unit)?) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = AzmnSizes.headerHeight)
            .padding(horizontal = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) {
            TextButton(onClick = onBack, modifier = Modifier.heightIn(min = AzmnSizes.minTouch)) {
                Icon(
                    imageVector = Icons.AutoMirrored.Filled.ArrowBack,
                    contentDescription = null,
                    tint = AzmnColors.primary,
                    modifier = Modifier.size(AzmnSizes.icon),
                )
            }
        } else {
            Spacer(Modifier.width(AzmnSpacing.sm))
        }
        Text(
            text = stringResource(R.string.notifications),
            modifier = Modifier.weight(1f),
            style = AzmnType.headerTitle.toTextStyle(),
            color = AzmnColors.primaryDark,
            maxLines = 1,
        )
    }
}

/** One notification: the unread dot, the title, the body and when it arrived. */
@Composable
fun NotificationRow(
    notification: ListNotifications200ResponseItemsInner,
    whenText: String?,
    onClick: () -> Unit,
) {
    AzmnCard(modifier = Modifier.clickable(onClick = onClick), padding = AzmnSpacing.sm) {
        Row(verticalAlignment = Alignment.Top) {
            Box(
                Modifier
                    .padding(top = 6.dp, end = AzmnSpacing.sm)
                    .size(8.dp)
                    .clip(CircleShape)
                    .background(if (notification.read) AzmnColors.subtle else AzmnColors.primary),
            )
            Column(Modifier.weight(1f)) {
                Text(
                    text = notification.title,
                    style = AzmnType.bodyStrong.toTextStyle(),
                    color = AzmnColors.textPrimary,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
                if (notification.body.isNotEmpty()) {
                    Text(
                        text = notification.body,
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
                if (whenText != null) {
                    Text(whenText, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                }
            }
        }
    }
}

/** The centre itself: the unread switch, mark-all-read, the rows, and the pager. */
@Composable
fun NotificationsCentre(
    filter: NotificationFilter,
    items: List<ListNotifications200ResponseItemsInner>,
    unread: Int,
    loading: Boolean,
    loadingMore: Boolean,
    failure: String?,
    hasMore: Boolean,
    onFilter: (NotificationFilter) -> Unit,
    onOpen: (ListNotifications200ResponseItemsInner) -> Unit,
    onMarkAllRead: () -> Unit,
    onMore: () -> Unit,
    onRetry: () -> Unit,
) {
    LazyColumn(
        modifier = Modifier.fillMaxSize().background(AzmnColors.background),
        contentPadding = PaddingValues(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        item {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = if (unread > 0) unread.toString() else "",
                    modifier = Modifier.weight(1f),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                Text(
                    text = stringResource(R.string.filter_unread),
                    modifier = Modifier
                        .clip(RoundedCornerShape(AzmnRadii.chip))
                        .background(if (filter == NotificationFilter.Unread) AzmnColors.primary else AzmnColors.surface)
                        .clickable { onFilter(if (filter == NotificationFilter.Unread) NotificationFilter.All else NotificationFilter.Unread) }
                        .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
                    style = AzmnType.caption.toTextStyle(),
                    color = if (filter == NotificationFilter.Unread) AzmnColors.onPrimary else AzmnColors.textPrimary,
                )
            }
        }
        if (unread > 0) {
            item {
                Text(
                    text = stringResource(R.string.mark_all_read),
                    modifier = Modifier
                        .clip(RoundedCornerShape(AzmnRadii.chip))
                        .clickable(onClick = onMarkAllRead)
                        .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.primary,
                )
            }
        }
        when {
            loading && items.isEmpty() -> item { AzmnLoading() }
            failure != null && items.isEmpty() -> item {
                AzmnMessageState(
                    // FIX-ERRTEXT-01: the failed load shows the code's own line, not the network one.
                    title = stringResource(notificationErrorStringId(failure)),
                    actionLabel = stringResource(R.string.retry),
                    onAction = onRetry,
                )
            }
            items.isEmpty() -> item {
                AzmnMessageState(
                    title = stringResource(if (filter == NotificationFilter.Unread) R.string.no_unread_notifications else R.string.no_notifications),
                )
            }
            else -> {
                items(items, key = { it.id.toString() }) { notification ->
                    NotificationRow(notification, notificationWhen(notification.createdAt)) { onOpen(notification) }
                }
                if (hasMore) {
                    item {
                        AzmnSecondaryButton(
                            label = stringResource(R.string.retry),
                            enabled = !loadingMore,
                            onClick = onMore,
                        )
                    }
                }
            }
        }
    }
}

private val timeFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm", java.util.Locale("ar", "EG"))
private val dayFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("d MMM", java.util.Locale("ar", "EG"))

/** Today shows the clock time; anything older shows the day. Same rule as the Flutter row. */
fun notificationWhen(value: OffsetDateTime?): String? {
    if (value == null) return null
    val zone = value.atZoneSameInstant(ZoneId.systemDefault())
    val today = java.time.LocalDate.now(ZoneId.systemDefault())
    return if (zone.toLocalDate() == today) zone.toLocalTime().format(timeFormat) else zone.toLocalDate().format(dayFormat)
}

/**
 * The push notice. The app owns the permission request and the token; this only says what is true, and a build with no
 * credentials says so rather than pretending.
 */
@Composable
fun PushNoticeView(state: PushState, onEnable: (() -> Unit)?, onDismiss: (() -> Unit)?) {
    if (state == PushState.Registered) return
    AzmnCard(padding = AzmnSpacing.sm) {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
            Text(
                text = stringResource(R.string.push_explainer_title),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
            Text(
                text = stringResource(R.string.push_explainer_body),
                style = AzmnType.secondary.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                if (onEnable != null) {
                    Text(
                        text = stringResource(R.string.push_explainer_enable),
                        modifier = Modifier
                            .clip(RoundedCornerShape(AzmnRadii.chip))
                            .clickable(onClick = onEnable)
                            .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.primary,
                    )
                }
                if (onDismiss != null) {
                    Text(
                        text = stringResource(R.string.push_explainer_later),
                        modifier = Modifier
                            .clip(RoundedCornerShape(AzmnRadii.chip))
                            .clickable(onClick = onDismiss)
                            .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                }
            }
            if (state == PushState.Denied) {
                Text(
                    text = stringResource(R.string.push_enable_from_settings),
                    style = AzmnType.caption.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
        }
    }
}

/**
 * FIX-ERRTEXT-01: the fallback used to be the network line, so a conflict, a validation refusal, an insufficient stock or a
 * status this build cannot read all told the user to check the connection. The list is `errors.dart` in
 * `packages/edmn_design`; `network` is the only code that says that now, and a code this build does not know says the
 * generic line. Each module keeps its own copy because `R.string` belongs to the module that reads it (`core/strings` is
 * resources only), which is the same reason the mapper was already repeated here.
 */
fun notificationErrorStringId(code: String?): Int = when (code) {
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
