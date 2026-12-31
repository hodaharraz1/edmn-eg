package eg.edmn.azmn.admin

import android.content.res.Configuration
import java.util.Locale

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import kotlinx.coroutines.launch
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnIconGlyph
import eg.edmn.azmn.core.design.AzmnIcons
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSizes
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnSpinner
import eg.edmn.azmn.core.design.AzmnTextStyle
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle

/**
 * The admin app's components, built from the design system's tokens only - the same names the Flutter screens use
 * (EdmnCard, EdmnStatusChip, EdmnNotice, EdmnStatTile, EdmnTrackingTimeline), so a screen reads the same on both.
 */
// The one bridge every admin style goes through, and the same one the design system already ships: naming the family
// here is what puts Cairo on the 50-odd places that call it, and the weight rule stays in a single place.
fun AzmnTextStyle.textStyle(): TextStyle = toTextStyle()

@Composable
fun AdminScreen(
    title: String,
    onBack: (() -> Unit)? = null,
    actions: @Composable () -> Unit = {},
    // Flutter keeps each screen's inset inside its own list, and it is not the same number everywhere: the dashboard's
    // list is inset `EdmnSpacing.sm` on every side, top included (`dashboard_screen.dart:45`), while the sign-in, MFA
    // and revoke-sessions lists use 16. A screen whose inset belongs inside its list passes `PaddingValues(0.dp)` here
    // and puts the number in that list's own `contentPadding`, so it scrolls with the content the way Flutter's does.
    // The default is the 16 gutter with no top inset, which is what the screens with no Flutter twin still use.
    contentPadding: PaddingValues = PaddingValues(horizontal = AzmnSpacing.screen),
    content: @Composable () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(AzmnColors.background),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = AzmnSpacing.screen)
                .heightIn(min = AzmnSizes.headerHeight),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (onBack != null) {
                Text(
                    text = "<",
                    style = AzmnType.pageTitle.textStyle(),
                    color = AzmnColors.primary,
                    modifier = Modifier
                        .size(AzmnSizes.minTouch)
                        .clickable { onBack() }
                        .padding(top = 2.dp),
                )
                Spacer(Modifier.width(AzmnSpacing.xs))
            }
            Text(
                text = title,
                style = AzmnType.headerTitle.textStyle(),
                color = AzmnColors.textPrimary,
                modifier = Modifier.weight(1f),
            )
            actions()
        }
        Box(Modifier.fillMaxSize().padding(contentPadding)) { content() }
    }
}

@Composable
fun AdminCard(
    modifier: Modifier = Modifier,
    onClick: (() -> Unit)? = null,
    padding: Dp = AzmnSpacing.md,
    content: @Composable () -> Unit,
) {
    val shape = RoundedCornerShape(AzmnRadii.card)
    val clickable = if (onClick != null) modifier.fillMaxWidth().clickable { onClick() } else modifier.fillMaxWidth()
    // Flutter's EdmnCard lifts every card with `Material(elevation: 1.5, shadowColor: textPrimary at 12%)`, which the
    // engine paints as a Material elevation shadow. This is the platform's own elevation shadow at the same height and
    // colour; Android only honours the two colours from API 28, and below that it paints its default shadow colour.
    val lift = clickable.shadow(
        elevation = 1.5.dp,
        shape = shape,
        ambientColor = AzmnColors.textPrimary.copy(alpha = 0.12f),
        spotColor = AzmnColors.textPrimary.copy(alpha = 0.12f),
    )
    Surface(
        modifier = lift,
        shape = shape,
        color = AzmnColors.surface,
        border = BorderStroke(1.dp, AzmnColors.border),
    ) {
        Box(Modifier.padding(padding)) { content() }
    }
}

@Composable
fun AdminStatusChip(code: String, labelRes: Int = adminStatus(code).first, tone: Tone = adminStatus(code).second) {
    val (background, foreground) = when (tone) {
        Tone.neutral -> AzmnColors.subtle to AzmnColors.textSecondary
        Tone.info -> AzmnColors.infoLight to AzmnColors.primary
        Tone.success -> AzmnColors.successLight to AzmnColors.success
        Tone.warning -> AzmnColors.warningLight to AzmnColors.warning
        Tone.danger -> AzmnColors.errorLight to AzmnColors.error
    }
    Box(
        modifier = Modifier
            .background(background, RoundedCornerShape(AzmnRadii.chip))
            .padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xxs),
    ) {
        Text(
            text = if (labelRes == UNKNOWN_LABEL) code else stringResource(labelRes),
            style = AzmnType.secondary.textStyle().copy(fontWeight = FontWeight.W700),
            color = foreground,
        )
    }
}

@Composable
fun AdminNotice(messageRes: Int, tone: Tone = Tone.neutral) {
    val (background, foreground) = when (tone) {
        Tone.warning -> AzmnColors.warningLight to AzmnColors.warning
        Tone.danger -> AzmnColors.errorLight to AzmnColors.error
        Tone.success -> AzmnColors.successLight to AzmnColors.success
        else -> AzmnColors.primaryLight to AzmnColors.primaryDark
    }
    val glyph = noticeGlyph(tone)
    val iconSize = with(LocalDensity.current) { AzmnSizes.icon.toSp() }
    Surface(
        modifier = Modifier.fillMaxWidth(),
        shape = RoundedCornerShape(AzmnRadii.small),
        color = background,
    ) {
        // The glyph in front of the sentence, the way Flutter's EdmnNotice draws it: a Row aligned to the top, the icon
        // at EdmnSizes.icon (22dp), then the message taking the rest of the width.
        Row(
            modifier = Modifier.padding(AzmnSpacing.sm),
            verticalAlignment = Alignment.Top,
        ) {
            Text(
                text = AzmnIcons.glyph(glyph),
                style = TextStyle(fontFamily = AzmnIcons.fontFamily, fontSize = iconSize),
                color = foreground,
            )
            Spacer(Modifier.width(AzmnSpacing.xs))
            Text(
                text = stringResource(messageRes),
                style = AzmnType.secondary.textStyle(),
                color = foreground,
                modifier = Modifier.weight(1f),
            )
        }
    }
}

/**
 * The glyph Flutter's `EdmnNotice` picks for each tone, by the name the Material icon face gives it. The codepoints are
 * read from that face - the same artifact Flutter ships, already linked by both apps as `AzmnIcons` - not from memory.
 */
private fun noticeGlyph(tone: Tone): Int = when (tone) {
    Tone.success -> 0xF634 // check_circle_outline_rounded
    Tone.warning -> 0xF800 // hourglass_top_rounded
    Tone.danger -> 0xF712 // error_outline_rounded
    else -> 0xF815 // info_outline_rounded
}

/**
 * Flutter's `EdmnStatTile` (`packages/edmn_design/lib/src/components/cards.dart:461`): the card padded at `sm`, the tone's
 * glyph at `AzmnSizes.icon` inside a 40dp circle filled with the tone at 10%, then the label at `secondary`/textSecondary
 * and the value at `section`/textPrimary on one line, shrunk when it does not fit.
 */
@Composable
fun AdminStatTile(
    labelRes: Int,
    value: String,
    glyph: Int,
    tint: Color = AzmnColors.primary,
    modifier: Modifier = Modifier,
) {
    AdminCard(modifier = modifier, padding = AzmnSpacing.sm) {
        Row(verticalAlignment = Alignment.Top) {
            Box(
                modifier = Modifier.size(40.dp).background(tint.copy(alpha = 0.1f), CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                AzmnIconGlyph(glyph, AzmnSizes.icon, tint)
            }
            Spacer(Modifier.width(AzmnSpacing.xs))
            Column(Modifier.weight(1f)) {
                Text(
                    text = stringResource(labelRes),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.textSecondary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                FittedStatValue(value)
            }
        }
    }
}

/**
 * The tile's value at `section`/textPrimary, scaled down to the column it has: Flutter wraps the same text in
 * `FittedBox(fit: BoxFit.scaleDown)`, so a long amount shrinks instead of truncating.
 */
@Composable
private fun FittedStatValue(value: String) {
    val style = AzmnType.section.textStyle()
    val measurer = rememberTextMeasurer()
    BoxWithConstraints {
        val room = constraints.maxWidth
        val natural = measurer.measure(AnnotatedString(value), style = style, maxLines = 1).size.width
        val size = if (natural > room && natural > 0) style.fontSize * (room.toFloat() / natural) else style.fontSize
        Text(
            text = value,
            style = style.copy(fontSize = size),
            color = AzmnColors.textPrimary,
            maxLines = 1,
            softWrap = false,
        )
    }
}

/** A price from server piastres, always LTR digits, exactly like the Flutter EgpText. */
@Composable
fun AdminEgp(piastres: Int?, style: TextStyle = AzmnType.body.textStyle(), color: Color = AzmnColors.textPrimary) {
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Text(text = formatEgp(piastres), style = style, color = color, maxLines = 1)
    }
}

@Composable
fun AdminButton(
    textRes: Int,
    onClick: () -> Unit,
    enabled: Boolean = true,
    primary: Boolean = true,
    /**
     * ADMIN-CONFIRM-01: the one tap that cannot be undone reads as such. Same shape and size as every other button,
     * filled with the error colour so it is the only red thing on the screen.
     */
    danger: Boolean = false,
) {
    val background = when {
        danger -> AzmnColors.error
        primary -> AzmnColors.primary
        else -> AzmnColors.surface
    }
    val foreground = when {
        danger -> AzmnColors.onPrimary
        primary -> AzmnColors.onPrimary
        else -> AzmnColors.textPrimary
    }
    Surface(
        modifier = Modifier
            .height(AzmnSizes.buttonHeight)
            .clickable(enabled = enabled) { onClick() },
        shape = RoundedCornerShape(AzmnRadii.button),
        color = if (enabled) background else AzmnColors.subtle,
        border = if (primary || danger) null else BorderStroke(1.dp, AzmnColors.border),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
            Text(
                text = stringResource(textRes),
                style = AzmnType.button.textStyle(),
                color = if (enabled) foreground else AzmnColors.disabled,
            )
        }
    }
}

@Composable
fun AdminChip(labelRes: Int, literal: String? = null, selected: Boolean, onClick: () -> Unit) {
    Surface(
        modifier = Modifier
            .heightIn(min = AzmnSizes.minTouch)
            .clickable { onClick() },
        shape = RoundedCornerShape(AzmnRadii.chip),
        // Flutter's `chipTheme` (`packages/edmn_design/lib/src/theme.dart`): `selectedColor` is `primary`, the background
        // is `surface`, the side is a 1 `border` in both states, the label is `EdmnType.bodyStrong` (14 / w600) in
        // `primaryDark`, and the selected label is the `secondaryLabelStyle` in `onPrimary`.
        color = if (selected) AzmnColors.primary else AzmnColors.surface,
        border = BorderStroke(1.dp, AzmnColors.border),
    ) {
        Box(Modifier.padding(horizontal = AzmnSpacing.sm, vertical = AzmnSpacing.xs), contentAlignment = Alignment.Center) {
            Text(
                text = literal ?: stringResource(labelRes),
                style = AzmnType.bodyStrong.textStyle(),
                color = if (selected) AzmnColors.onPrimary else AzmnColors.primaryDark,
            )
        }
    }
}

@Composable
fun AdminField(field: DetailField) {
    val label = field.label ?: if (field.labelRes != 0) stringResource(field.labelRes) else null
    val value = when {
        field.money != null -> formatEgp(field.money)
        field.ok != null -> stringResource(if (field.ok) R.string.admin_yes else R.string.admin_no)
        field.valueRes != 0 && field.text == null -> stringResource(field.valueRes)
        // ADMIN-CODES-01: a code this build has no sentence for is shown as itself, so it can be reported.
        field.unknownCode != null -> stringResource(R.string.admin_code_unknown_with, field.unknownCode)
        else -> buildString {
            if (field.prefixRes != 0) {
                append(stringResource(field.prefixRes))
                if (field.text != null) append(' ')
            }
            if (field.text != null) append(field.text)
            if (field.suffixRes != 0) {
                append(" (")
                append(stringResource(field.suffixRes))
                append(')')
            }
        }
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp),
        verticalAlignment = Alignment.Top,
    ) {
        if (label != null) {
            Text(
                text = label,
                style = AzmnType.secondary.textStyle(),
                color = AzmnColors.textSecondary,
                modifier = Modifier.width(120.dp),
            )
        }
        val valueModifier = Modifier.weight(1f)
        if (value.isEmpty()) {
            Spacer(valueModifier)
        } else if (field.ltr) {
            CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
                Text(text = value, style = AzmnType.body.textStyle(), color = AzmnColors.textPrimary, modifier = valueModifier)
            }
        } else {
            Text(text = value, style = AzmnType.body.textStyle(), color = AzmnColors.textPrimary, modifier = valueModifier)
        }
    }
}

@Composable
fun AdminSectionView(section: DetailSection) {
    AdminCard(Modifier.padding(bottom = AzmnSpacing.sm)) {
        Column(Modifier.fillMaxWidth()) {
            val title = section.title ?: if (section.titleRes != 0) stringResource(section.titleRes) else null
            if (title != null) {
                Text(title, style = AzmnType.section.textStyle(), color = AzmnColors.textPrimary)
                Spacer(Modifier.height(AzmnSpacing.xs))
            }
            for (field in section.fields) AdminField(field)
            for (note in section.notes) {
                Surface(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = AzmnSpacing.xs),
                    shape = RoundedCornerShape(AzmnRadii.small),
                    color = when {
                        note.internal -> AzmnColors.warningLight
                        note.staff -> AzmnColors.primaryLight
                        else -> AzmnColors.subtle
                    },
                ) {
                    Column(Modifier.padding(AzmnSpacing.xs)) {
                        Text(note.header, style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
                        Text(note.body, style = AzmnType.body.textStyle(), color = AzmnColors.textPrimary)
                    }
                }
            }
            if (section.timeline.isNotEmpty()) {
                AdminTimeline(section.timeline)
            } else if (section.fields.isEmpty() && section.notes.isEmpty() && section.titleRes == R.string.admin_section_timeline) {
                Text(
                    text = stringResource(R.string.admin_no_timeline),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.textSecondary,
                )
            }
        }
    }
}

/** Newest state last, with the last step marked as current - the Flutter EdmnTrackingTimeline, without the dots. */
@Composable
fun AdminTimeline(entries: List<TimelineEntry>) {
    Column {
        for ((index, entry) in entries.withIndex()) {
            val current = index == entries.lastIndex
            Row(Modifier.fillMaxWidth().padding(vertical = 4.dp), verticalAlignment = Alignment.Top) {
                Box(
                    Modifier
                        .padding(top = 6.dp)
                        .size(8.dp)
                        .background(if (current) AzmnColors.primary else AzmnColors.disabled, CircleShape),
                )
                Spacer(Modifier.width(AzmnSpacing.xs))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = if (adminStatus(entry.status).first == UNKNOWN_LABEL) entry.status else stringResource(adminStatus(entry.status).first),
                        style = AzmnType.bodyStrong.textStyle(),
                        color = AzmnColors.textPrimary,
                    )
                    val detail = listOfNotNull(formatTime(entry.at).ifEmpty { null }, entry.detail?.ifEmpty { null })
                        .joinToString(" $SEP ")
                    if (detail.isNotEmpty()) {
                        Text(detail, style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
                    }
                }
            }
        }
    }
}

@Composable
fun AdminLoading() {
    Box(Modifier.fillMaxWidth().padding(AzmnSpacing.xxl), contentAlignment = Alignment.Center) {
        AzmnSpinner()
    }
}

@Composable
fun AdminEmpty(messageRes: Int = R.string.admin_empty_list) {
    Box(Modifier.fillMaxWidth().padding(AzmnSpacing.xxl), contentAlignment = Alignment.Center) {
        Text(stringResource(messageRes), style = AzmnType.secondary.textStyle(), color = AzmnColors.textSecondary)
    }
}

/** A refusal or a failure, with the retry the Flutter ErrorView offers. */
@Composable
fun AdminError(failure: AdminFailure?, onRetry: () -> Unit) {
    Column(Modifier.fillMaxWidth().padding(AzmnSpacing.md)) {
        Text(
            text = stringResource(errorMessageRes(failure?.code)),
            style = AzmnType.body.textStyle(),
            color = AzmnColors.error,
        )
        Spacer(Modifier.height(AzmnSpacing.sm))
        AdminButton(R.string.retry, onRetry, primary = false)
    }
}

/** Server problem codes -> the sentences the app already ships, exactly like Flutter's apiErrorMessage. */
fun errorMessageRes(code: String?): Int = when (code) {
    "unauthenticated" -> R.string.error_unauthenticated
    "forbidden" -> R.string.error_forbidden
    "not_found" -> R.string.error_not_found
    "validation", "validation_failed" -> R.string.error_validation
    "rate_limited" -> R.string.error_rate_limited
    "mfa_required" -> R.string.error_mfa_required
    "step_up_required" -> R.string.error_step_up_required
    "conflict" -> R.string.error_conflict
    "invalid_state" -> R.string.error_invalid_state
    "idempotency_in_progress", "idempotency_key_required", "idempotency_key_reused" -> R.string.error_idempotency
    "insufficient_stock" -> R.string.error_insufficient_stock
    "insufficient_balance" -> R.string.error_insufficient_balance
    "feature_disabled" -> R.string.error_feature_disabled
    "identity_required" -> R.string.error_identity_required
    "seller_required" -> R.string.error_seller_required
    "internal_error", "server_error" -> R.string.error_internal
    else -> R.string.error_network
}

@Composable
fun AdminTextField(
    value: String,
    onValueChange: (String) -> Unit,
    labelRes: Int,
    enabled: Boolean = true,
    singleLine: Boolean = true,
    numeric: Boolean = false,
    ltr: Boolean = false,
    /**
     * A secret: the password field. PASSWORD-ADMIN-01 - the admin sign-in drew the password in clear text, so anyone
     * standing behind the operator read it off the screen. The customer app's field has been obscured all along
     * (`AzmnField(obscure = true)`).
     */
    secure: Boolean = false,
) {
    val field = @Composable {
        OutlinedTextField(
            value = value,
            onValueChange = onValueChange,
            label = { Text(stringResource(labelRes), style = AzmnType.secondary.textStyle()) },
            enabled = enabled,
            singleLine = singleLine,
            textStyle = AzmnType.body.textStyle(),
            shape = RoundedCornerShape(AzmnRadii.field),
            visualTransformation = if (secure) PasswordVisualTransformation() else VisualTransformation.None,
            modifier = Modifier.fillMaxWidth(),
        )
    }
    if (ltr || numeric) {
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { field() }
    } else {
        field()
    }
}

/** A value that must read left to right whatever the interface direction: an id, an email, a tracking number, a secret. */
@Composable
fun LtrText(text: String, style: TextStyle = AzmnType.body.textStyle(), color: Color = AzmnColors.textPrimary) {
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Text(text = text, style = style, color = color)
    }
}

/**
 * Loads once per key, with a retry: the shape every screen that reads one thing shares. The failure is kept, not thrown,
 * so a refused call draws the sentence and the retry instead of taking the screen down.
 */
@Composable
fun <T : Any> LoadOnce(key: Any?, load: suspend () -> T, keepOnFailure: Boolean = false, content: @Composable (T) -> Unit) {
    val attempt = remember { mutableStateOf(0) }
    val data = remember { mutableStateOf<T?>(null) }
    val failure = remember { mutableStateOf<AdminFailure?>(null) }
    val loading = remember { mutableStateOf(true) }
    LaunchedEffect(key, attempt.value) {
        loading.value = true
        failure.value = null
        try {
            data.value = load()
        } catch (e: AdminFailure) {
            failure.value = e
        } catch (e: Exception) {
            failure.value = AdminFailure(null, e.message)
        } finally {
            loading.value = false
        }
    }
    val value = data.value
    when {
        // FIX-ADMINDETAIL-KEEP-01: a reload that failed used to replace the record with a full-screen error, so an action
        // that had just succeeded on the server looked like it had wiped the dispute. With keepOnFailure the record
        // stays and the reason appears above it; the full-screen state is only for a first load that never arrived.
        keepOnFailure && value != null -> Column {
            failure.value?.let { AdminError(it) { attempt.value += 1 } }
            content(value)
        }
        loading.value -> AdminLoading()
        failure.value != null -> AdminError(failure.value) { attempt.value += 1 }
        value != null -> content(value)
        else -> AdminEmpty()
    }
}

/**
 * The second-factor prompt a sensitive action needs. The screen hands it the action to repeat: the server refuses the
 * write with `step_up_required`, the user enters a code, and the same write is sent again once it is accepted - the
 * Flutter screens' `afterStepUp` retry, with the retry kept by the caller.
 */
@Composable
fun StepUpGate(model: AdminModel, pending: (() -> Unit)?, onDone: () -> Unit) {
    if (pending == null) return
    val scope = rememberCoroutineScope()
    val code = remember { mutableStateOf("") }
    AdminCard {
        Column(Modifier.fillMaxWidth()) {
            Text(
                text = stringResource(R.string.error_step_up_required),
                style = AzmnType.body.textStyle(),
                color = AzmnColors.warning,
            )
            Spacer(Modifier.height(AzmnSpacing.xs))
            AdminTextField(
                value = code.value,
                // ADMIN-CODES-01: same rule as the sign-in code field - the Arabic number pad's ٠١٢٣ becomes 0123.
                onValueChange = { code.value = azmnLatinDigits(it).filter { c -> c in '0'..'9' }.take(AdminLimits.MFA_CODE_LENGTH) },
                labelRes = R.string.code_hint,
                numeric = true,
            )
            if (code.value.isNotEmpty() && !AdminLimits.isMfaCode(code.value)) {
                Text(
                    text = stringResource(R.string.admin_code_not_six),
                    style = AzmnType.secondary.textStyle(),
                    color = AzmnColors.error,
                )
            }
            Spacer(Modifier.height(AzmnSpacing.xs))
            AdminButton(
                textRes = R.string.verify,
                enabled = AdminLimits.isMfaCode(code.value) && !model.busy,
                onClick = {
                    scope.launch {
                        if (model.stepUp(code.value)) {
                            onDone()
                            pending()
                        }
                    }
                },
            )
        }
    }
}

/**
 * The step every action that changes something goes through.
 *
 * ADMIN-CONFIRM-01: the screen hands over the action it was about to run; this asks first, and the action runs only when
 * the reviewer confirms. Dismissing leaves everything exactly as it was - no request was sent yet, so there is nothing to
 * undo. The confirm button takes the danger colour for the actions that cannot be taken back.
 */
@Composable
fun AdminConfirmHost(pending: ConfirmRequest?, onDismiss: () -> Unit) {
    val request = pending ?: return
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Surface(shape = RoundedCornerShape(AzmnRadii.card), color = AzmnColors.background) {
            Column(
                Modifier
                    .fillMaxWidth()
                    .padding(AzmnSpacing.md),
            ) {
                Text(
                    text = stringResource(request.confirmation.titleRes),
                    style = AzmnType.cardTitle.textStyle(),
                    color = AzmnColors.textPrimary,
                )
                Spacer(Modifier.height(AzmnSpacing.xs))
                val argument = request.confirmation.messageArg
                Text(
                    text = if (argument != null) {
                        stringResource(request.confirmation.messageRes, argument)
                    } else {
                        stringResource(request.confirmation.messageRes)
                    },
                    style = AzmnType.body.textStyle(),
                    color = AzmnColors.textSecondary,
                )
                Spacer(Modifier.height(AzmnSpacing.md))
                AdminButton(
                    textRes = R.string.confirm,
                    danger = request.confirmation.danger,
                    onClick = {
                        // The dialog closes first: the action may open the step-up gate, and two dialogs on top of each
                        // other would leave the reviewer with a code prompt they cannot see.
                        onDismiss()
                        request.run()
                    },
                )
                Spacer(Modifier.height(AzmnSpacing.xs))
                AdminButton(textRes = R.string.cancel, primary = false, onClick = onDismiss)
            }
        }
    }
}

/**
 * ADMIN-POLISH-01: a plural sentence with Western digits.
 *
 * The console prints every number the Western way - money goes through [formatEgp] - and a plural formatted with the
 * device locale prints ٣ on an Arabic phone where the rest of the screen prints 3. Only the digits change; the language,
 * the grammar and the plural resource stay those of the screen.
 */
@Composable
fun westernPlural(id: Int, count: Int): String {
    // LocalContext is the language-wrapped context AdminRoot provides; LocalConfiguration is still the device's, so
    // the language is read from the context, not from LocalConfiguration.
    val context = LocalContext.current
    return remember(id, count, context) {
        val base = context.resources.configuration
        // Same language (so values/ or values-en/ and that language's plural rules), Latin digits only. Locale.US here
        // would load values-en/ and print the English sentence on an Arabic screen.
        val latin = Locale.Builder().setLocale(base.locales[0]).setUnicodeLocaleKeyword("nu", "latn").build()
        val western = Configuration(base).apply { setLocale(latin) }
        context.createConfigurationContext(western).resources.getQuantityString(id, count, count)
    }
}
