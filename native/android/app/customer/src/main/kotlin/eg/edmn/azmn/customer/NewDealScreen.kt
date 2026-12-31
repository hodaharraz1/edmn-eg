package eg.edmn.azmn.customer

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.IconButton
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.CreateDealRequest
import eg.edmn.azmn.core.network.addDealPhotos
import eg.edmn.azmn.core.network.createDeal
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.launch

/**
 * A new deal: what is being bought, its condition and how many. Creating it is the server's call - it answers with the
 * deal and the wizard step it expects next - and the app then opens the deal itself, where every later step and every
 * action lives.
 *
 * The photos go up right after the deal exists, because the server attaches them to the deal it just answered with. The
 * rest of Flutter's wizard (terms, delivery method and the review step) is saved one step at a time through a map-shaped
 * body; those steps land with the terms form, so this screen creates the deal, attaches the photos and hands over.
 */
@Composable
fun NewDealScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var title by remember { mutableStateOf("") }
    var description by remember { mutableStateOf("") }
    var quantity by remember { mutableStateOf("1") }
    var condition by remember { mutableStateOf(CreateDealRequest.Condition.NEW) }
    var busy by remember { mutableStateOf(false) }
    // One key for the deal being created: a retry after a lost response must not open a second deal.
    val createIntent = remember { MoneyIntent() }
    var failure by remember { mutableStateOf<String?>(null) }
    var tried by remember { mutableStateOf(false) }
    // The deal the server already created. A second press after a failed photo upload must not open a second deal.
    var createdId by remember { mutableStateOf<java.util.UUID?>(null) }
    var photos by remember { mutableStateOf<List<PickedFile>>(emptyList()) }
    // The photos carry their own key: a retry of the upload is the same upload, not a new one.
    var photoIntent by remember { mutableStateOf(MoneyIntent()) }
    val pickPhoto = rememberPhotoPicker { picked ->
        if (photos.size < MAX_DEAL_PHOTOS) photos = photos + picked
    }

    val quantityValue = quantity.toIntOrNull()
    val valid = title.trim().length >= 3 && description.trim().length >= 10 && quantityValue != null && quantityValue > 0

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.new_deal), help = stringResource(R.string.new_deal_help))
        }
        Column(
            Modifier
                .fillMaxSize()
                .verticalScroll(rememberScrollState())
                .padding(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            AzmnField(
                value = title,
                onValueChange = { title = it },
                label = stringResource(R.string.deal_title_hint),
                isError = tried && title.trim().length < 3,
                supporting = if (tried && title.trim().length < 3) stringResource(R.string.field_required) else null,
            )
            AzmnField(
                value = description,
                onValueChange = { description = it },
                label = stringResource(R.string.deal_description_hint),
                singleLine = false,
                isError = tried && description.trim().length < 10,
                supporting = if (tried && description.trim().length < 10) stringResource(R.string.field_required) else null,
            )
            AzmnSectionHeader(title = stringResource(R.string.condition_label))
            Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.xs)) {
                ConditionPill(stringResource(R.string.condition_new), condition == CreateDealRequest.Condition.NEW, Modifier.weight(1f)) {
                    condition = CreateDealRequest.Condition.NEW
                }
                ConditionPill(stringResource(R.string.condition_used), condition == CreateDealRequest.Condition.USED, Modifier.weight(1f)) {
                    condition = CreateDealRequest.Condition.USED
                }
            }
            AzmnField(
                value = quantity,
                onValueChange = { quantity = azmnLatinDigits(it).filter { ch -> ch.isDigit() } },
                label = stringResource(R.string.quantity_hint),
                keyboardType = KeyboardType.Number,
                isError = tried && (quantityValue == null || quantityValue <= 0),
                supporting = if (tried && (quantityValue == null || quantityValue <= 0)) stringResource(R.string.field_required) else null,
            )
            AzmnSectionHeader(title = stringResource(R.string.photos))
            photos.forEachIndexed { index, photo ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(photo.name, modifier = Modifier.weight(1f), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                    IconButton(onClick = { photos = photos.filterIndexed { i, _ -> i != index } }) {
                        Icon(Icons.Filled.Close, contentDescription = null, tint = AzmnColors.textSecondary)
                    }
                }
            }
            if (photos.size < MAX_DEAL_PHOTOS) {
                AzmnSecondaryButton(label = stringResource(R.string.pick_image), modifier = Modifier.fillMaxWidth()) {
                    pickPhoto.gallery()
                }
            }
            AzmnNotice(message = stringResource(R.string.deal_no_release_note), tone = AzmnTone.Info)
            if (failure != null) {
                Text(stringResource(errorText(failure)), style = AzmnType.secondary.toTextStyle(), color = AzmnColors.error)
            }
            AzmnPrimaryButton(label = stringResource(R.string.new_deal), loading = busy) {
                tried = true
                val count = quantityValue
                if (!valid || count == null) return@AzmnPrimaryButton
                scope.launch {
                    busy = true
                    failure = null
                    try {
                        val dealId = createdId ?: state.api.createDeal(
                            CreateDealRequest(
                                title = title.trim(),
                                description = description.trim(),
                                condition = condition,
                                quantity = count,
                            ),
                            createIntent.key,
                        ).let {
                            createIntent.onSuccess()
                            createdId = it.id
                            it.id
                        }
                        if (photos.isNotEmpty()) {
                            try {
                                state.api.addDealPhotos(dealId, photos.map { it.bytes to it.name }, photoIntent.key)
                                photoIntent.onSuccess()
                                photos = emptyList()
                            } catch (refused: AuthFailure) {
                                // A rejected file can be removed and replaced; an ambiguous failure keeps the key so a
                                // retry is the same upload, exactly as the Flutter wizard does it.
                                if (refused.code == "validation") photoIntent = MoneyIntent()
                                throw refused
                            }
                        }
                        nav.pop()
                        nav.push(Route.Feature("deals", "detail", mapOf("dealId" to dealId.toString())))
                    } catch (refused: AuthFailure) {
                        createIntent.onFailure(refused.code)
                        failure = refused.code ?: "network"
                    } catch (_: Exception) {
                        createIntent.onFailure("network")
                        failure = "network"
                    } finally {
                        busy = false
                    }
                }
            }
        }
    }
}

@Composable
private fun ConditionPill(label: String, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    AzmnPrimaryButton(
        label = label,
        modifier = modifier,
        color = if (selected) AzmnColors.primary else AzmnColors.subtle,
        contentColor = if (selected) AzmnColors.onPrimary else AzmnColors.textPrimary,
        onClick = onClick,
    )
}

/** The server's own cap on a deal's photos; the picker stops offering more at it. */
private const val MAX_DEAL_PHOTOS = 6
