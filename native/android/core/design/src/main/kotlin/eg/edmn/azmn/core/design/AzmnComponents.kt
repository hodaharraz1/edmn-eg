package eg.edmn.azmn.core.design

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.CircularProgressIndicator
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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp

/**
 * The one component library every screen draws with: buttons, fields, cards, notices, states.
 *
 * A screen never declares a colour, a radius, a height or a text size of its own; it asks for a component here and the
 * component reads the generated tokens. That is what keeps the two native apps looking like the Flutter app they replace
 * and keeps a token change to one file.
 */

/** How loud a notice or a status chip is. Maps onto the four semantic colour pairs in the tokens. */
enum class AzmnTone { Success, Danger, Warning, Info }

@Composable
fun AzmnPrimaryButton(
    label: String,
    modifier: Modifier = Modifier,
    loading: Boolean = false,
    enabled: Boolean = true,
    color: Color = AzmnColors.primary,
    contentColor: Color = AzmnColors.onPrimary,
    onClick: () -> Unit,
) {
    Button(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().height(AzmnSizes.buttonHeight),
        enabled = enabled && !loading,
        shape = RoundedCornerShape(AzmnRadii.button),
        colors = ButtonDefaults.buttonColors(
            containerColor = color,
            contentColor = contentColor,
            disabledContainerColor = AzmnColors.disabled,
            disabledContentColor = AzmnColors.onPrimary,
        ),
    ) {
        if (loading) {
            CircularProgressIndicator(
                modifier = Modifier.size(AzmnSizes.iconSm),
                color = contentColor,
                strokeWidth = 2.dp,
            )
        } else {
            Text(text = label, style = AzmnType.button.toTextStyle(), maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
fun AzmnSecondaryButton(
    label: String,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
    onClick: () -> Unit,
) {
    OutlinedButton(
        onClick = onClick,
        modifier = modifier.fillMaxWidth().height(AzmnSizes.secondaryButtonHeight),
        enabled = enabled,
        shape = RoundedCornerShape(AzmnRadii.button),
        border = BorderStroke(Hairline, AzmnColors.primary),
        colors = ButtonDefaults.outlinedButtonColors(contentColor = AzmnColors.primary),
    ) {
        Text(text = label, style = AzmnType.button.toTextStyle(), maxLines = 1, overflow = TextOverflow.Ellipsis)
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
    Column(modifier = modifier.fillMaxWidth()) {
        OutlinedTextField(
            value = value,
            onValueChange = { next -> onValueChange(if (maxLength != null) next.take(maxLength) else next) },
            modifier = Modifier.fillMaxWidth(),
            enabled = enabled,
            singleLine = singleLine,
            isError = isError,
            label = { Text(text = label, style = AzmnType.secondary.toTextStyle()) },
            textStyle = AzmnType.body.toTextStyle().copy(color = AzmnColors.textPrimary),
            shape = RoundedCornerShape(AzmnRadii.field),
            visualTransformation = if (obscure) PasswordVisualTransformation() else androidx.compose.ui.text.input.VisualTransformation.None,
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

@Composable
fun AzmnNotice(
    message: String,
    tone: AzmnTone,
    modifier: Modifier = Modifier,
    title: String? = null,
) {
    val background = when (tone) {
        AzmnTone.Success -> AzmnColors.successLight
        AzmnTone.Danger -> AzmnColors.errorLight
        AzmnTone.Warning -> AzmnColors.warningLight
        AzmnTone.Info -> AzmnColors.infoLight
    }
    val foreground = when (tone) {
        AzmnTone.Success -> AzmnColors.success
        AzmnTone.Danger -> AzmnColors.error
        AzmnTone.Warning -> AzmnColors.warning
        AzmnTone.Info -> AzmnColors.primaryDark
    }
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(AzmnRadii.small))
            .background(background)
            .padding(AzmnSpacing.sm),
    ) {
        if (title != null) {
            Text(text = title, style = AzmnType.bodyStrong.toTextStyle(), color = foreground)
            Spacer(modifier = Modifier.height(AzmnSpacing.xxs))
        }
        Text(text = message, style = AzmnType.secondary.toTextStyle(), color = foreground)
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
    Box(
        modifier = modifier
            .fillMaxWidth()
            .azmnCardShadow(radius = AzmnRadii.card)
            .clip(RoundedCornerShape(AzmnRadii.card))
            .background(AzmnColors.surface)
            .border(Hairline, AzmnColors.border, RoundedCornerShape(AzmnRadii.card))
            .padding(padding),
    ) {
        content()
    }
}

@Composable
fun AzmnSectionHeader(
    title: String,
    modifier: Modifier = Modifier,
    actionLabel: String? = null,
    onAction: (() -> Unit)? = null,
) {
    Row(
        modifier = modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xs),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween,
    ) {
        Text(text = title, style = AzmnType.section.toTextStyle(), color = AzmnColors.primaryDark)
        if (actionLabel != null && onAction != null) {
            TextButton(onClick = onAction) {
                Text(text = actionLabel, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.primary)
            }
        }
    }
}

/**
 * A whole screen in one state: loading, a failure with a retry, or nothing to show.
 *
 * Screens use this instead of drawing their own empty and error views, so a failure always offers the same way out.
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
        verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        Text(text = title, style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary, textAlign = TextAlign.Center)
        if (body != null) {
            Text(text = body, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary, textAlign = TextAlign.Center)
        }
        if (actionLabel != null && onAction != null) {
            AzmnSecondaryButton(label = actionLabel, modifier = Modifier.width(AzmnSizes.buttonHeight * 3), onClick = onAction)
        }
    }
}

@Composable
fun AzmnLoading(modifier: Modifier = Modifier) {
    Box(modifier = modifier.fillMaxWidth().heightIn(min = AzmnSizes.minTouch * 2), contentAlignment = Alignment.Center) {
        CircularProgressIndicator(color = AzmnColors.primary, strokeWidth = 2.dp)
    }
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
    }
    val foreground = when (tone) {
        AzmnTone.Success -> AzmnColors.success
        AzmnTone.Danger -> AzmnColors.error
        AzmnTone.Warning -> AzmnColors.warning
        AzmnTone.Info -> AzmnColors.primaryDark
    }
    Text(
        text = label,
        modifier = modifier
            .clip(RoundedCornerShape(AzmnRadii.small))
            .background(background)
            .padding(horizontal = AzmnSpacing.xs, vertical = AzmnSpacing.xxs),
        style = AzmnType.caption.toTextStyle(),
        color = foreground,
        maxLines = 1,
    )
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
