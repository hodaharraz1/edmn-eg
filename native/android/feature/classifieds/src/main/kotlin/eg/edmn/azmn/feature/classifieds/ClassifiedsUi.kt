package eg.edmn.azmn.feature.classifieds

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.AzmnMoney
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.session.AuthFailure
import eg.edmn.azmn.core.strings.R
import kotlinx.coroutines.CancellationException

/** The three states a network-backed screen can be in. A failure carries the problem code, never a sentence. */
sealed interface Load<out T> {
    data object Loading : Load<Nothing>
    data class Ready<T>(val value: T) : Load<T>
    data class Failed(val code: String) : Load<Nothing>
}

/**
 * Run [block] when [key] changes or the user taps retry. Cancellation is not a failure; every other exception becomes a
 * code, so the screen picks its own string and no copy lives in Kotlin.
 */
@Composable
fun <T> rememberLoad(key: Any?, block: suspend () -> T): Pair<State<Load<T>>, () -> Unit> {
    var attempt by remember { mutableIntStateOf(0) }
    val state = produceState<Load<T>>(Load.Loading, key, attempt) {
        value = Load.Loading
        value = try {
            Load.Ready(block())
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (refused: AuthFailure) {
            Load.Failed(refused.code ?: "unknown")
        } catch (_: Exception) {
            Load.Failed("network")
        }
    }
    return state to { attempt += 1 }
}

/** A failed load: the same way out everywhere, so a screen never invents its own error layout. */
@Composable
fun LoadFailure(code: String, onRetry: () -> Unit) {
    AzmnMessageState(
        title = stringResource(R.string.state_error_title),
        body = errorText(code),
        actionLabel = stringResource(R.string.retry),
        onAction = onRetry,
    )
}

/** A problem code to a sentence. Unknown codes keep the generic one: a wrong guess would mislead. */
/** The string resource a failure code shows. Kept apart from [errorText] so a callback can read copy by id. */
/**
 * FIX-ERRTEXT-01: the fallback used to be the network line, so a conflict, a validation refusal, an insufficient stock or a
 * status this build cannot read all told the user to check the connection. The list is `errors.dart` in
 * `packages/edmn_design`; `network` is the only code that says that now, and a code this build does not know says the
 * generic line. Each module keeps its own copy because `R.string` belongs to the module that reads it (`core/strings` is
 * resources only), which is the same reason the mapper was already repeated here.
 */
fun errorStringId(code: String?): Int = when (code) {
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

@Composable
fun errorText(code: String): String = stringResource(errorStringId(code))

/** A screen header: back, title, and up to two actions. The shell draws no top bar, so each screen owns its own. */
@Composable
fun ClassifiedsHeader(
    title: String,
    onBack: (() -> Unit)?,
    actions: List<Pair<ImageVector, () -> Unit>> = emptyList(),
) {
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
        for (action in actions) {
            IconButton(onClick = action.second, modifier = Modifier.size(AzmnSizes.minTouch)) {
                Icon(action.first, contentDescription = null, tint = AzmnColors.primary, modifier = Modifier.size(AzmnSizes.icon))
            }
        }
    }
}

/** The status label and tone of a listing. Unknown statuses render as themselves rather than as an empty chip. */
@Composable
fun StatusChip(status: String) {
    val label = when (status) {
        ClassifiedStatus.DRAFT -> stringResource(R.string.classifieds_status_draft)
        ClassifiedStatus.PENDING -> stringResource(R.string.classifieds_status_pending)
        ClassifiedStatus.ACTIVE -> stringResource(R.string.classifieds_status_active)
        ClassifiedStatus.SOLD -> stringResource(R.string.classifieds_status_sold)
        ClassifiedStatus.RENTED -> stringResource(R.string.classifieds_status_rented)
        ClassifiedStatus.EXPIRED -> stringResource(R.string.classifieds_status_expired)
        ClassifiedStatus.REJECTED -> stringResource(R.string.classifieds_status_rejected)
        ClassifiedStatus.REMOVED -> stringResource(R.string.classifieds_status_removed)
        else -> status
    }
    val tone = when (status) {
        ClassifiedStatus.ACTIVE -> AzmnTone.Success
        ClassifiedStatus.PENDING -> AzmnTone.Warning
        ClassifiedStatus.REJECTED, ClassifiedStatus.REMOVED -> AzmnTone.Danger
        else -> AzmnTone.Info
    }
    AzmnStatusChip(label = label, tone = tone)
}

/**
 * A listing card: photo, title, price, the negotiable note, the one-line spec summary, the place and the date. The photo
 * is drawn by the caller ([image]) because the image loader belongs to the app, not to this module.
 */
@Composable
fun ListingCard(
    title: String,
    pricePiasters: Int?,
    negotiable: Boolean,
    specLine: String,
    place: String,
    publishedAt: String?,
    status: String?,
    onClick: () -> Unit,
    image: @Composable (Modifier) -> Unit,
) {
    AzmnCard(modifier = Modifier.clickable(onClick = onClick), padding = AzmnSpacing.sm) {
        Row {
            Box(Modifier.size(96.dp).clip(RoundedCornerShape(AzmnRadii.small)).background(AzmnColors.subtle)) {
                image(Modifier.size(96.dp))
            }
            Spacer(Modifier.width(AzmnSpacing.sm))
            Column(Modifier.weight(1f)) {
                Text(title, style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(AzmnSpacing.xxs))
                Text(AzmnMoney.egp(pricePiasters), style = AzmnType.price.toTextStyle(), color = AzmnColors.primary)
                if (negotiable) {
                    Text(stringResource(R.string.classifieds_negotiable), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                }
                if (specLine.isNotEmpty()) {
                    Text(specLine, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                if (place.isNotEmpty()) {
                    Text(place, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    if (publishedAt != null) {
                        Text(publishedAt, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary, modifier = Modifier.weight(1f))
                    }
                    if (status != null) StatusChip(status)
                }
            }
        }
    }
}

/**
 * A field whose options open in a dialog: the long lists (13 brands, 27 governorates) stay readable and there is no
 * dropdown state to reset when the step rebuilds.
 */
@Composable
fun ChoiceField(
    label: String,
    value: String?,
    options: List<Pair<String, String>>,
    onPick: (String?) -> Unit,
    modifier: Modifier = Modifier,
    clearable: Boolean = true,
) {
    var open by remember { mutableStateOf(false) }
    val shown = options.firstOrNull { it.first == value }?.second ?: stringResource(R.string.classifieds_optional)
    Column(modifier) {
        Text(label, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
        Spacer(Modifier.height(AzmnSpacing.xxs))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(AzmnSizes.fieldHeight)
                .clip(RoundedCornerShape(AzmnRadii.field))
                .background(AzmnColors.surface)
                .clickable { open = true }
                .padding(horizontal = AzmnSpacing.md),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = shown,
                modifier = Modifier.weight(1f),
                style = AzmnType.body.toTextStyle(),
                color = if (value == null) AzmnColors.textSecondary else AzmnColors.textPrimary,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            Icon(Icons.Filled.KeyboardArrowDown, contentDescription = null, tint = AzmnColors.textSecondary)
        }
        Spacer(Modifier.height(AzmnSpacing.sm))
    }
    if (open) {
        AlertDialog(
            onDismissRequest = { open = false },
            title = { Text(label, style = AzmnType.cardTitle.toTextStyle()) },
            text = {
                Column(Modifier.heightIn(max = 420.dp)) {
                    if (clearable && value != null) {
                        ChoiceRow(stringResource(R.string.classifieds_filters_clear), selected = false) {
                            open = false
                            onPick(null)
                        }
                    }
                    for (option in options) {
                        ChoiceRow(option.second, selected = option.first == value) {
                            open = false
                            onPick(option.first)
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { open = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun ChoiceRow(label: String, selected: Boolean, onPick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = AzmnSizes.minTouch)
            .clickable(onClick = onPick)
            .padding(vertical = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(label, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
        if (selected) Icon(Icons.Filled.Check, contentDescription = null, tint = AzmnColors.primary, modifier = Modifier.size(AzmnSizes.iconSm))
    }
}

/** The footer of a paged list: loading, a failure with retry, or a button that asks for the next page. */
@Composable
fun PagerFooter(loading: Boolean, hasMore: Boolean, failure: String?, onMore: () -> Unit) {
    when {
        loading -> AzmnLoading()
        failure != null -> LoadFailure(failure, onMore)
        hasMore -> AzmnSecondaryButton(
            label = stringResource(R.string.load_more),
            modifier = Modifier.padding(AzmnSpacing.sm),
            onClick = onMore,
        )
    }
}
