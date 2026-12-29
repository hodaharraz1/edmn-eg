package eg.edmn.azmn.core.design

import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.Icon
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.Icons
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * The one component library every screen draws with: buttons, fields, cards, notices, states.
 *
 * A screen never declares a colour, a radius, a height or a text size of its own; it asks for a component here and the
 * component reads the generated tokens. That is what keeps the two native apps looking like the Flutter app they replace
 * and keeps a token change to one file.
 */

/** How loud a notice or a status chip is. Maps onto the four semantic colour pairs in the tokens. */
enum class AzmnTone { Success, Danger, Warning, Info, Neutral }

/**
 * A Material codepoint drawn in the icon face: the same glyph Flutter's `Icon` draws, at the size the caller names.
 */
@Composable
fun AzmnIconGlyph(codepoint: Int, size: Dp, color: Color) {
    Text(
        text = AzmnIcons.glyph(codepoint),
        style = TextStyle(
            fontFamily = AzmnIcons.fontFamily,
            fontSize = with(LocalDensity.current) { size.toSp() },
            color = color,
        ),
    )
}

/**
 * Flutter's `EdmnStatusChipSmall` (`cards.dart:193-210`): the condition chip drawn on a product photo, in the pale
 * primary pair rather than the semantic tones [AzmnStatusChip] uses.
 */
@Composable
fun AzmnStatusChipSmall(label: String, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(AzmnColors.primaryLight)
            .padding(horizontal = AzmnSpacing.xs, vertical = 2.dp),
    ) {
        Text(text = label, style = AzmnType.caption.toTextStyle(), color = AzmnColors.primaryDark)
    }
}

/**
 * Flutter's `EdmnSaveButton` (`cards.dart:1072-1102`): a 32 circle on `surface` with a 1pt `border` side, the filled
 * heart in `brandRed` when saved and the outline heart in `textSecondary` when not, the glyph at `size * 0.56`.
 */
@Composable
fun AzmnSaveButton(
    saved: Boolean,
    label: String,
    onToggle: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 32.dp,
) {
    Box(
        modifier = modifier
            .size(size)
            .clip(CircleShape)
            .background(AzmnColors.surface)
            .border(1.dp, AzmnColors.border, CircleShape)
            .clickable(onClickLabel = label) { onToggle() },
        contentAlignment = Alignment.Center,
    ) {
        AzmnIconGlyph(
            codepoint = if (saved) AzmnIcons.FavoriteRounded else AzmnIcons.FavoriteBorderRounded,
            size = size * 0.56f,
            color = if (saved) AzmnColors.brandRed else AzmnColors.textSecondary,
        )
    }
}

/**
 * The filled pill: `EdmnSizes.buttonHeight` high, `EdmnRadii.button` corners, `EdmnType.button` label (15/600), an
 * optional icon at `EdmnSizes.icon` with an `xs` gap, and Flutter's disabled pair: the border colour behind the disabled
 * colour, not a dimmed primary.
 */
@Composable
fun AzmnPrimaryButton(
    label: String,
    modifier: Modifier = Modifier,
    loading: Boolean = false,
    enabled: Boolean = true,
    color: Color = AzmnColors.primary,
    contentColor: Color = AzmnColors.onPrimary,
    icon: Int? = null,
    onClick: () -> Unit,
) {
    val live = enabled && !loading
    Button(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().height(AzmnSizes.buttonHeight),
        enabled = live,
        shape = RoundedCornerShape(AzmnRadii.button),
        colors = ButtonDefaults.buttonColors(
            containerColor = color,
            contentColor = contentColor,
            disabledContainerColor = AzmnColors.border,
            disabledContentColor = AzmnColors.disabled,
        ),
    ) {
        if (loading) {
            // Flutter's `EdmnPrimaryButton` draws its busy spinner at 22 across, stroke 2.4, in `EdmnColors.disabled`
            // (`packages/edmn_design/lib/src/components/controls.dart:38-44`).
            AzmnSpinner(size = 22.dp, stroke = 2.4.dp, color = AzmnColors.disabled)
        } else {
            if (icon != null) {
                AzmnIconGlyph(icon, AzmnSizes.icon, contentColor)
                Spacer(Modifier.width(AzmnSpacing.xs))
            }
            Text(text = label, style = AzmnType.button.toTextStyle(), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

/**
 * The outlined pill: primary label with a 1.2dp border, the error colour when `destructive`, and the border colour when
 * it cannot be pressed. `compact` is Flutter's small variant: 36 high, `sm` side padding, 14/600 label, 18 icon.
 */
@Composable
fun AzmnSecondaryButton(
    label: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    loading: Boolean = false,
    compact: Boolean = false,
    destructive: Boolean = false,
    icon: Int? = null,
    onClick: () -> Unit,
) {
    val live = enabled && !loading
    val tint = if (destructive) AzmnColors.error else AzmnColors.primary
    OutlinedButton(
        onClick = onClick,
        modifier = (if (compact) modifier else modifier.fillMaxWidth())
            .height(if (compact) 36.dp else AzmnSizes.secondaryButtonHeight),
        enabled = live,
        shape = RoundedCornerShape(AzmnRadii.button),
        border = BorderStroke(1.2.dp, if (live) tint else AzmnColors.border),
        contentPadding = PaddingValues(horizontal = if (compact) AzmnSpacing.sm else AzmnSpacing.md),
        colors = ButtonDefaults.outlinedButtonColors(contentColor = tint),
    ) {
        if (loading) {
            // Flutter's `EdmnSecondaryButton` draws 18 across, stroke 2, and takes the colour from
            // `progressIndicatorTheme` (`controls.dart:91-94`, `theme.dart:143-145`: `EdmnColors.primary`).
            AzmnSpinner(size = 18.dp, stroke = 2.dp, color = AzmnColors.primary)
        } else {
            if (icon != null) {
                AzmnIconGlyph(icon, if (compact) AzmnSizes.iconSm else AzmnSizes.icon, tint)
                Spacer(Modifier.width(AzmnSpacing.xs))
            }
            Text(
                text = label,
                style = if (compact) AzmnType.bodyStrong.toTextStyle() else AzmnType.button.toTextStyle(),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

/** Flutter's `TextButton`: primary label at `EdmnType.bodyStrong` (14/600), no border and no fill. */
@Composable
fun AzmnTextButton(label: String, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    TextButton(onClick = onClick, modifier = modifier, enabled = enabled) {
        Text(text = label, style = AzmnType.bodyStrong.toTextStyle(), maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

private val numericKeyboards = setOf(KeyboardType.Number, KeyboardType.Decimal, KeyboardType.Phone, KeyboardType.NumberPassword)

/** Arabic-Indic (U+0660..) and Persian (U+06F0..) digits to Western ones, the Arabic decimal mark to a point, the Arabic thousands mark dropped. */
fun azmnLatinDigits(text: String): String = buildString(text.length) {
    for (c in text) {
        when (c) {
            in '\u0660'..'\u0669' -> append('0' + (c - '\u0660'))
            in '\u06F0'..'\u06F9' -> append('0' + (c - '\u06F0'))
            '\u066B' -> append('.')
            '\u066C' -> Unit
            else -> append(c)
        }
    }
}

/**
 * One labelled field.
 *
 * [isError] plus [supporting] is how a screen says what is wrong with a value; the field itself never decides that,
 * because the rule belongs to the form that owns the value.
 */
@Composable
fun AzmnField(
    value: String,
    onValueChange: (String) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    singleLine: Boolean = true,
    isError: Boolean = false,
    supporting: String? = null,
    obscure: Boolean = false,
    maxLength: Int? = null,
    keyboardType: KeyboardType = KeyboardType.Text,
) {
    // Flutter's suffix eye (`controls.dart:200-211`): a password field can be revealed.
    val revealed = remember { mutableStateOf(false) }
    Column(modifier = modifier.fillMaxWidth()) {
        OutlinedTextField(
            value = value,
            onValueChange = { typed ->
                // An Arabic keyboard types Arabic-Indic digits in a number field; `toIntOrNull` refuses them, so amounts, quantities
                // and codes were rejected with their button off and no reason given. Number fields keep Western digits.
                val next = if (keyboardType in numericKeyboards) azmnLatinDigits(typed) else typed
                onValueChange(if (maxLength != null) next.take(maxLength) else next)
            },
            modifier = Modifier.fillMaxWidth(),
            enabled = enabled,
            singleLine = singleLine,
            isError = isError,
            label = { Text(text = label, style = AzmnType.secondary.toTextStyle()) },
            textStyle = AzmnType.body.toTextStyle().copy(color = AzmnColors.textPrimary),
            shape = RoundedCornerShape(AzmnRadii.field),
            visualTransformation = if (obscure && !revealed.value) {
                PasswordVisualTransformation()
            } else {
                androidx.compose.ui.text.input.VisualTransformation.None
            },
            trailingIcon = if (obscure) {
                {
                    Box(Modifier.clickable { revealed.value = !revealed.value }) {
                        AzmnIconGlyph(
                            codepoint = if (revealed.value) AzmnIcons.VisibilityOffOutlined else AzmnIcons.VisibilityOutlined,
                            size = AzmnSizes.icon,
                            color = AzmnColors.textSecondary,
                        )
                    }
                }
            } else {
                null
            },
            keyboardOptions = KeyboardOptions(keyboardType = keyboardType),
            colors = OutlinedTextFieldDefaults.colors(
                focusedBorderColor = AzmnColors.primary,
                unfocusedBorderColor = AzmnColors.border,
                errorBorderColor = AzmnColors.error,
                focusedLabelColor = AzmnColors.primary,
                unfocusedLabelColor = AzmnColors.textSecondary,
                cursorColor = AzmnColors.primary,
            ),
        )
        if (supporting != null) {
            Text(
                text = supporting,
                modifier = Modifier.padding(start = AzmnSpacing.xs, top = AzmnSpacing.xxs),
                style = AzmnType.caption.toTextStyle(),
                color = if (isError) AzmnColors.error else AzmnColors.textSecondary,
            )
        }
    }
}

/**
 * Flutter's `EdmnNotice`: a tinted box carrying a tone icon and the message. The tone picks the `*Light` fill and the
 * matching ink, info takes the primary pair, and the message itself stays `textPrimary` while the icon takes the tone
 * colour. The icon is the tone's own unless the caller names one, which is Flutter's optional `icon:` argument.
 */
@Composable
fun AzmnNotice(
    message: String,
    tone: AzmnTone,
    modifier: Modifier = Modifier,
    title: String? = null,
    icon: Int? = null,
) {
    val background = when (tone) {
        AzmnTone.Success -> AzmnColors.successLight
        AzmnTone.Danger -> AzmnColors.errorLight
        AzmnTone.Warning -> AzmnColors.warningLight
        // Flutter's notice has no neutral tone; its default branch draws the info colours (`status.dart:390-394`).
        AzmnTone.Info, AzmnTone.Neutral -> AzmnColors.primaryLight
    }
    val foreground = when (tone) {
        AzmnTone.Success -> AzmnColors.success
        AzmnTone.Danger -> AzmnColors.error
        AzmnTone.Warning -> AzmnColors.warning
        AzmnTone.Info, AzmnTone.Neutral -> AzmnColors.primaryDark
    }
    val toneIcon = when (tone) {
        AzmnTone.Neutral -> AzmnIcons.InfoOutlineRounded
        AzmnTone.Success -> AzmnIcons.CheckCircleOutlineRounded
        AzmnTone.Danger -> AzmnIcons.ErrorOutlineRounded
        AzmnTone.Warning -> AzmnIcons.HourglassTopRounded
        AzmnTone.Info -> AzmnIcons.InfoOutlineRounded
    }
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.small))
            .background(background)
            .padding(AzmnSpacing.sm),
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
        verticalAlignment = Alignment.Top,
    ) {
        AzmnIconGlyph(codepoint = icon ?: toneIcon, size = AzmnSizes.icon, color = foreground)
        Column(modifier = Modifier.weight(1f)) {
            if (title != null) {
                Text(
                    text = title,
                    style = AzmnType.bodyStrong.copy(weight = FontWeight.W700).toTextStyle(),
                    color = foreground,
                )
                Spacer(modifier = Modifier.height(AzmnSpacing.xxs))
            }
            Text(text = message, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textPrimary)
        }
    }
}

/**
 * Flutter's `EdmnMotionQuantityStepper` (`motion_quantity_stepper.dart:32-133`): a `surface` pill with a 1dp `border`
 * and the chip radius, `[+] 28-wide value [-]`, 36dp buttons carrying the `add_rounded`/`remove_rounded` glyphs at 18,
 * and a step only while the value stays inside `min..max`. `enabled = false` is Flutter's nil `onChanged`: the same
 * pill with both buttons dead, which is how the product page stops the stepper on an unavailable variant.
 */
@Composable
fun AzmnQuantityStepper(
    value: Int,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    min: Int = 1,
    max: Int = 99,
    onChange: (Int) -> Unit = {},
) {
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(AzmnColors.surface)
            .border(1.dp, AzmnColors.border, RoundedCornerShape(AzmnRadii.chip)),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // Minus on the left and plus on the right in both languages: in Arabic that is [+] value [-] from the start,
        // as Flutter draws it; in English the start is the left, so the order turns round ("+ 1 -" read wrongly).
        val rightToLeft = androidx.compose.ui.platform.LocalLayoutDirection.current == androidx.compose.ui.unit.LayoutDirection.Rtl
        val plus: @Composable () -> Unit = {
            AzmnStepperButton(AzmnIcons.AddRounded, enabled = enabled && value + 1 in min..max) { onChange(value + 1) }
        }
        val minus: @Composable () -> Unit = {
            AzmnStepperButton(AzmnIcons.RemoveRounded, enabled = enabled && value - 1 in min..max) { onChange(value - 1) }
        }
        if (rightToLeft) plus() else minus()
        Box(Modifier.width(28.dp), contentAlignment = Alignment.Center) {
            Text(
                text = value.toString(),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = AzmnColors.textPrimary,
                textAlign = TextAlign.Center,
            )
        }
        if (rightToLeft) minus() else plus()
    }
}

@Composable
private fun AzmnStepperButton(glyph: Int, enabled: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(36.dp)
            .clickable(enabled = enabled, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        AzmnIconGlyph(glyph, AzmnSizes.iconSm, if (enabled) AzmnColors.textPrimary else AzmnColors.disabled)
    }
}

/** Test-money notices are the loudest thing the app shows: real money is switched off and nothing moves. */
@Composable
fun AzmnTestMoneyNotice(message: String, modifier: Modifier = Modifier) {
    AzmnNotice(message = message, tone = AzmnTone.Warning, modifier = modifier)
}

@Composable
fun AzmnCard(
    modifier: Modifier = Modifier,
    padding: androidx.compose.ui.unit.Dp = AzmnSpacing.md,
    content: @Composable () -> Unit,
) {
    // Flutter's `EdmnCard` is a `Material(elevation: 1.5, shadowColor: textPrimary at 12%)` (`cards.dart:26-35`), and
    // the engine paints that as an elevation shadow on the card's own shape (`_MaterialInterior` -> `PhysicalShape`,
    // material.dart:548 and :927). It is not the `EdmnShadows.card` BoxShadow, which other widgets do use. So the card
    // carries the platform's own elevation shadow at the same height and colour; Android honours the two colours from
    // API 28 and paints its default shadow colour below that, and minSdk is 24.
    val shape = RoundedCornerShape(AzmnRadii.card)
    Box(
        modifier = modifier
            .fillMaxWidth()
            .shadow(
                elevation = 1.5.dp,
                shape = shape,
                clip = false,
                ambientColor = AzmnColors.textPrimary.copy(alpha = 0.12f),
                spotColor = AzmnColors.textPrimary.copy(alpha = 0.12f),
            )
            .clip(shape)
            .background(AzmnColors.surface)
            .border(Hairline, AzmnColors.border, shape)
            .padding(padding),
    ) {
        content()
    }
}

@Composable
fun AzmnSectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    icon: Int? = null,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            if (icon != null) {
                // Flutter's optional leading icon (`layout.dart:352-355`): `EdmnSizes.icon` (22) in `primary`, an `xs` gap.
                AzmnIconGlyph(icon, AzmnSizes.icon, AzmnColors.primary)
                Spacer(Modifier.width(AzmnSpacing.xs))
            }
            // Flutter's section title is `EdmnType.cardTitle` at w700 in `textPrimary` (`layout.dart:356-361`):
            // 16 at w700, not the 20 of `AzmnType.section` -- and not the w600 the `cardTitle` token carries.
            Text(
                text = title,
                style = AzmnType.cardTitle.toTextStyle().copy(fontWeight = FontWeight.W700),
                color = AzmnColors.textPrimary,
            )
        }
        if (actionLabel != null && onAction != null) {
            TextButton(onClick = onAction) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    // `EdmnType.secondary` at w700 in primary (`layout.dart:366-372`): 12.
                    Text(
                        text = actionLabel,
                        style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.W700),
                        color = AzmnColors.primary,
                    )
                    // `Icons.chevron_right_rounded` at `EdmnSizes.iconSm` right after the label (`layout.dart:373`).
                    AzmnIconGlyph(AzmnIcons.ChevronRightRounded, AzmnSizes.iconSm, AzmnColors.primary)
                }
            }
        }
    }
}

/**
 * A whole screen in one state: loading, a failure with a retry, or nothing to show.
 *
 * Screens use this instead of drawing their own empty and error views, so a failure always offers the same way out.
 *
 * Flutter's shape (`states.dart:78-140`): the title is `EdmnType.cardTitle` (16) at w700, the message is
 * `EdmnType.body` (14) in the secondary colour, an `xs` gap sits between them, and the action is a 220-wide primary
 * button an `lg` below.
 */
@Composable
fun AzmnMessageState(
    title: String,
    modifier: Modifier = Modifier,
    body: String? = null,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    Column(
        modifier = modifier.fillMaxWidth().padding(AzmnSpacing.xl),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            text = title,
            style = AzmnType.cardTitle.toTextStyle().copy(fontWeight = FontWeight.W700),
            color = AzmnColors.textPrimary,
            textAlign = TextAlign.Center,
        )
        if (body != null) {
            Text(
                text = body,
                modifier = Modifier.padding(top = AzmnSpacing.xs),
                style = AzmnType.body.toTextStyle(),
                color = AzmnColors.textSecondary,
                textAlign = TextAlign.Center,
            )
        }
        if (actionLabel != null && onAction != null) {
            AzmnPrimaryButton(
                label = actionLabel,
                modifier = Modifier.padding(top = AzmnSpacing.lg).width(220.dp),
                onClick = onAction,
            )
        }
    }
}

@Composable
fun AzmnLoading(modifier: Modifier = Modifier) {
    // FIX-SPEED-01: the placeholder rows the screen is about to fill, instead of a bare spinner, so the layout does not
    // jump when the data lands. Same component the design system ships (`EdmnSkeletonList`), which is also what every
    // full-screen load state in the app uses.
    AzmnSkeletonList(modifier = modifier)
}

@Composable
fun AzmnBackButton(onBack: () -> Unit) {
    TextButton(onClick = onBack, modifier = Modifier.heightIn(min = AzmnSizes.minTouch)) {
        Icon(
            imageVector = Icons.AutoMirrored.Filled.ArrowBack,
            contentDescription = null,
            tint = AzmnColors.primary,
            modifier = Modifier.size(AzmnSizes.icon),
        )
    }
}

@Composable
fun AzmnStatusChip(label: String, tone: AzmnTone, modifier: Modifier = Modifier) {
    val background = when (tone) {
        AzmnTone.Success -> AzmnColors.successLight
        AzmnTone.Danger -> AzmnColors.errorLight
        AzmnTone.Warning -> AzmnColors.warningLight
        AzmnTone.Info -> AzmnColors.infoLight
        // Flutter's neutral chip is `subtle` with `textSecondary` ink (`status.dart:21`).
        AzmnTone.Neutral -> AzmnColors.subtle
    }
    val foreground = when (tone) {
        AzmnTone.Success -> AzmnColors.success
        AzmnTone.Danger -> AzmnColors.error
        AzmnTone.Warning -> AzmnColors.warning
        AzmnTone.Info -> AzmnColors.primaryDark
        AzmnTone.Neutral -> AzmnColors.textSecondary
    }
    Text(
        text = label,
        modifier = modifier
            // Flutter's chip radius is `EdmnRadii.chip` (999, a stadium), not `small`.
            .clip(RoundedCornerShape(AzmnRadii.chip))
            .background(background)
            .padding(horizontal = AzmnSpacing.xs, vertical = AzmnSpacing.xxs),
        style = AzmnType.caption.toTextStyle(),
        color = foreground,
        maxLines = 1,
    )
}

enum class AzmnStepState { Done, Current, Pending, Failed }

class AzmnTimelineStep(
    val title: String,
    val state: AzmnStepState,
    val time: String? = null,
    val detail: String? = null,
)

/**
 * Flutter's `EdmnTrackingTimeline` (`status.dart:64-160`): a green check for every finished step joined by a green line,
 * the current step in the brand blue, a pending step as a grey outline, and a failed one as a red cross. Each step's
 * title is `bodyStrong`, w800 while it is the current one and `textSecondary` while it is still pending, with its time
 * and detail under it. The steps come from the server's own events.
 */
@Composable
fun AzmnTrackingTimeline(steps: List<AzmnTimelineStep>, modifier: Modifier = Modifier) {
    Column(modifier) {
        steps.forEachIndexed { index, step ->
            val isLast = index == steps.lastIndex
            Row(modifier = Modifier.height(IntrinsicSize.Min)) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.width(32.dp)) {
                    when (step.state) {
                        AzmnStepState.Done -> TimelineDot(AzmnColors.success) {
                            AzmnIconGlyph(AzmnIcons.CheckRounded, 18.dp, AzmnColors.onPrimary)
                        }
                        AzmnStepState.Current -> TimelineDot(AzmnColors.primary) {
                            AzmnIconGlyph(AzmnIcons.CircleRounded, 10.dp, AzmnColors.onPrimary)
                        }
                        AzmnStepState.Failed -> TimelineDot(AzmnColors.error) {
                            AzmnIconGlyph(AzmnIcons.CloseRounded, 18.dp, AzmnColors.onPrimary)
                        }
                        AzmnStepState.Pending -> Box(
                            Modifier
                                .size(28.dp)
                                .clip(CircleShape)
                                .border(2.dp, AzmnColors.disabled, CircleShape),
                        )
                    }
                    if (!isLast) {
                        Box(
                            Modifier
                                .width(2.dp)
                                .weight(1f)
                                .background(if (step.state == AzmnStepState.Done) AzmnColors.success else AzmnColors.border),
                        )
                    }
                }
                Spacer(Modifier.width(AzmnSpacing.sm))
                Column(
                    Modifier
                        .weight(1f)
                        .padding(top = 2.dp, bottom = if (isLast) 0.dp else AzmnSpacing.lg),
                ) {
                    Text(
                        text = step.title,
                        style = AzmnType.bodyStrong
                            .copy(weight = if (step.state == AzmnStepState.Current) FontWeight.W800 else FontWeight.W700)
                            .toTextStyle(),
                        color = if (step.state == AzmnStepState.Pending) AzmnColors.textSecondary else AzmnColors.textPrimary,
                    )
                    step.time?.let {
                        Text(text = it, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                    }
                    step.detail?.let {
                        Text(text = it, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                    }
                }
            }
        }
    }
}

/** One 28 circle in a step's colour, with its glyph centred (`status.dart:161-180`). */
@Composable
private fun TimelineDot(color: Color, content: @Composable () -> Unit) {
    Box(
        modifier = Modifier
            .size(28.dp)
            .clip(CircleShape)
            .background(color),
        contentAlignment = Alignment.Center,
    ) { content() }
}

@Composable
fun AzmnOrDivider(text: String, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = AzmnSpacing.sm),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
    ) {
        HorizontalDivider(modifier = Modifier.weight(1f), color = AzmnColors.border)
        Text(text = text, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
        HorizontalDivider(modifier = Modifier.weight(1f), color = AzmnColors.border)
    }
}

@Composable
fun AzmnCheckboxRow(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    label: String,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier.fillMaxWidth().clickable { onCheckedChange(!checked) }.padding(vertical = AzmnSpacing.xxs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
    ) {
        Checkbox(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = CheckboxDefaults.colors(checkedColor = AzmnColors.primary, uncheckedColor = AzmnColors.border),
        )
        Text(text = label, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textPrimary)
    }
}

/** The onboarding dots: one per page, the current one filled. */
@Composable
fun AzmnPageDots(count: Int, index: Int, modifier: Modifier = Modifier) {
    Row(modifier = modifier, horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
        repeat(count) { dot ->
            Box(
                modifier = Modifier
                    .size(if (dot == index) AzmnSizes.iconSm else AzmnSizes.iconSm / 2)
                    .clip(RoundedCornerShape(AzmnRadii.small))
                    .background(if (dot == index) AzmnColors.primary else AzmnColors.border),
            )
        }
    }
}

/** Long-form copy: the FAQ answers, the terms, the how-it-works sheets. */
@Composable
fun AzmnBody(text: String, modifier: Modifier = Modifier, color: Color = AzmnColors.textPrimary) {
    Text(text = text, modifier = modifier.fillMaxWidth(), style = AzmnType.body.toTextStyle(), color = color)
}

/** A one-dp hairline as a stroke width, so borders never read as a heavy rule. */
private val Hairline = 1.dp

/** Prices: the same formatter the wallet and the cart use, in the price style. */
@Composable
fun AzmnPrice(piastres: Int?, modifier: Modifier = Modifier, color: Color = AzmnColors.textPrimary) {
    Text(text = AzmnMoney.egp(piastres), modifier = modifier, style = AzmnType.price.toTextStyle(), color = color, maxLines = 1)
}

/** A bold label above a value, the shape the detail screens use for every pair. */
@Composable
fun AzmnKeyValue(key: String, value: String, modifier: Modifier = Modifier) {
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xxs),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs),
    ) {
        Text(text = key, modifier = Modifier.weight(1f), style = AzmnType.body.toTextStyle(), color = AzmnColors.textSecondary)
        Text(
            text = value,
            modifier = Modifier.weight(1.2f),
            style = AzmnType.bodyStrong.toTextStyle(),
            color = AzmnColors.textPrimary,
            textAlign = TextAlign.End,
        )
    }
}

/** A row that goes somewhere: the catalog's categories, the account menu. */
@Composable
fun AzmnChevronRow(label: String, onClick: () -> Unit, modifier: Modifier = Modifier, supporting: String? = null) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .heightIn(min = AzmnSizes.minTouch)
            .padding(vertical = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(text = label, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
            if (supporting != null) {
                Text(text = supporting, style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
            }
        }
        Icon(
            imageVector = Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = AzmnColors.disabled,
            modifier = Modifier.size(AzmnSizes.icon),
        )
    }
}

/**
 * Flutter's `EdmnSkeletonList` (`packages/edmn_design/lib/src/components/states.dart:33-77`): the placeholder rows a
 * screen shows while its data loads, pulsing between 45% and full opacity over 900ms. Same numbers as Flutter: [rows]
 * 4 by default, row height 88, `screen` padding, `sm` between rows, `subtle` fill and the card radius.
 */
@Composable
fun AzmnSkeletonList(rows: Int = 4, rowHeight: Dp = 88.dp, modifier: Modifier = Modifier) {
    val pulse = rememberInfiniteTransition(label = "skeleton")
    val alpha by pulse.animateFloat(
        initialValue = 0.45f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(durationMillis = 900), RepeatMode.Reverse),
        label = "skeletonAlpha",
    )
    Column(
        modifier = modifier.fillMaxWidth().padding(AzmnSpacing.screen),
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        repeat(rows) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .height(rowHeight)
                    .clip(RoundedCornerShape(AzmnRadii.card))
                    .background(AzmnColors.subtle)
                    .alpha(alpha)
            )
        }
    }
}

/**
 * Flutter's `EdmnStepper` (`status.dart:188-275`): one circle per step with a connector between them, the number while
 * the step is current or still to come, a check once it is behind, and the label under each circle.
 */
@Composable
fun AzmnStepper(labels: List<String>, current: Int, modifier: Modifier = Modifier) {
    Row(modifier = modifier.fillMaxWidth(), verticalAlignment = Alignment.Top) {
        labels.forEachIndexed { i, label ->
            Column(
                modifier = Modifier.weight(1f),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(2.dp)
                            .background(if (i == 0) Color.Transparent else if (i <= current) AzmnColors.primary else AzmnColors.border),
                    )
                    Box(
                        modifier = Modifier
                            .size(28.dp)
                            .clip(CircleShape)
                            .background(if (i <= current) AzmnColors.primary else AzmnColors.border),
                        contentAlignment = Alignment.Center,
                    ) {
                        if (i < current) {
                            AzmnIconGlyph(AzmnIcons.CheckRounded, 18.dp, AzmnColors.onPrimary)
                        } else {
                            Text(
                                text = (i + 1).toString(),
                                style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.W700),
                                color = if (i == current) AzmnColors.onPrimary else AzmnColors.textSecondary,
                            )
                        }
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(2.dp)
                            .background(
                                if (i == labels.lastIndex) Color.Transparent else if (i < current) AzmnColors.primary else AzmnColors.border,
                            ),
                    )
                }
                Spacer(Modifier.height(AzmnSpacing.xxs))
                Text(
                    text = label,
                    style = AzmnType.secondary.toTextStyle().copy(fontWeight = FontWeight.W700),
                    color = if (i <= current) AzmnColors.primaryDark else AzmnColors.disabled,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

/**
 * Flutter's `EdmnAmountSummary` (`status.dart:277-355`): one row per amount, then the total in its own highlighted box.
 * Every figure is the server's; nothing here is added up.
 */
@Composable
fun AzmnAmountSummary(
    rows: List<Pair<String, Int?>>,
    totalLabel: String,
    totalPiastres: Int?,
    modifier: Modifier = Modifier,
    note: String? = null,
) {
    Column(modifier = modifier.fillMaxWidth()) {
        rows.forEach { (label, value) ->
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = AzmnSpacing.xxs, vertical = AzmnSpacing.xxs),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = label,
                    modifier = Modifier.weight(1f),
                    style = AzmnType.body.toTextStyle(),
                    color = AzmnColors.textSecondary,
                )
                Text(
                    text = AzmnMoney.egp(value),
                    style = AzmnType.bodyStrong.toTextStyle().copy(fontWeight = FontWeight.W700),
                    color = AzmnColors.textPrimary,
                )
            }
        }
        Spacer(Modifier.height(AzmnSpacing.xs))
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(AzmnRadii.small))
                .background(AzmnColors.primaryLight)
                .padding(horizontal = AzmnSpacing.md, vertical = AzmnSpacing.sm),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = totalLabel,
                modifier = Modifier.weight(1f),
                style = AzmnType.cardTitle.toTextStyle().copy(fontWeight = FontWeight.W800),
                color = AzmnColors.textPrimary,
            )
            Text(
                text = AzmnMoney.egp(totalPiastres),
                style = AzmnType.priceLarge.toTextStyle(),
                color = AzmnColors.textPrimary,
            )
        }
        if (note != null) {
            Text(
                text = note,
                modifier = Modifier.padding(top = AzmnSpacing.xs),
                style = AzmnType.secondary.toTextStyle(),
                color = AzmnColors.textSecondary,
            )
        }
    }
}
