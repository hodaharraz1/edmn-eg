package eg.edmn.azmn.feature.messaging

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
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
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.strings.R
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter

/** A chat header: back and a title. The shell draws no top bar, so each screen owns its own. */
@Composable
fun MessagesHeader(title: String, onBack: (() -> Unit)?) {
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
            text = title,
            modifier = Modifier.weight(1f),
            style = AzmnType.headerTitle.toTextStyle(),
            color = AzmnColors.primaryDark,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

/** One row of the inbox: who, what was last said, when, and the unread count when there is one. */
@Composable
fun ConversationRow(
    title: String,
    preview: String,
    whenText: String?,
    unread: Int,
    onClick: () -> Unit,
) {
    AzmnCard(modifier = Modifier.clickable(onClick = onClick), padding = AzmnSpacing.sm) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                Text(preview, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
            Column(horizontalAlignment = Alignment.End) {
                if (whenText != null) {
                    Text(whenText, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                }
                if (unread > 0) {
                    Text(
                        text = unread.toString(),
                        modifier = Modifier
                            .padding(top = AzmnSpacing.xxs)
                            .clip(RoundedCornerShape(AzmnRadii.chip))
                            .background(AzmnColors.primary)
                            .padding(horizontal = AzmnSpacing.xs, vertical = 2.dp),
                        style = AzmnType.caption.toTextStyle(),
                        color = AzmnColors.onPrimary,
                    )
                }
            }
        }
    }
}

/** One bubble: mine on the right in the brand colour, theirs on the left on the surface colour. */
@Composable
fun MessageBubble(
    body: String,
    mine: Boolean,
    time: String?,
    state: SendState?,
    hidden: Boolean,
) {
    val alignment = if (mine) Alignment.CenterEnd else Alignment.CenterStart
    val background = when {
        hidden -> AzmnColors.subtle
        mine -> AzmnColors.primary
        else -> AzmnColors.surface
    }
    val foreground = when {
        hidden -> AzmnColors.textSecondary
        mine -> AzmnColors.onPrimary
        else -> AzmnColors.textPrimary
    }
    Box(Modifier.fillMaxWidth(), contentAlignment = alignment) {
        Column(
            modifier = Modifier
                .widthIn(max = 300.dp)
                .clip(RoundedCornerShape(AzmnRadii.card))
                .background(background)
                .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs),
        ) {
            Text(
                text = if (hidden) stringResource(R.string.message_hidden) else body,
                style = AzmnType.body.toTextStyle(),
                color = foreground,
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                if (time != null) {
                    Text(time, style = AzmnType.caption.toTextStyle(), color = foreground)
                }
                if (state == SendState.Failed) {
                    Spacer(Modifier.width(AzmnSpacing.xs))
                    Text(stringResource(R.string.message_not_sent_retry), style = AzmnType.caption.toTextStyle(), color = AzmnColors.error)
                }
            }
        }
    }
}

private val timeFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("HH:mm", java.util.Locale("ar", "EG"))
private val dayFormat: DateTimeFormatter = DateTimeFormatter.ofPattern("d MMM", java.util.Locale("ar", "EG"))

/** The clock time of a message, in the device's zone. */
fun timeOf(value: OffsetDateTime?): String? =
    value?.atZoneSameInstant(ZoneId.systemDefault())?.toLocalTime()?.format(timeFormat)

/** The day of a message, for the separator and for an inbox row older than today. */
fun dayOfMessage(value: OffsetDateTime?): String? =
    value?.atZoneSameInstant(ZoneId.systemDefault())?.toLocalDate()?.format(dayFormat)
