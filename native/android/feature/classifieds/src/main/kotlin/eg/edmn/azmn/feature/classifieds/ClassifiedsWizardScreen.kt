package eg.edmn.azmn.feature.classifieds

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import eg.edmn.azmn.core.design.*
import eg.edmn.azmn.core.network.classifiedGovernorates
import eg.edmn.azmn.core.network.classifiedTaxonomy
import eg.edmn.azmn.core.network.createClassifiedListing
import eg.edmn.azmn.core.network.publishClassifiedListing
import java.util.UUID
import eg.edmn.azmn.core.network.api.models.GetClassifiedTaxonomy200Response
import eg.edmn.azmn.core.strings.R
import kotlinx.coroutines.launch
import java.io.File

/** One picked photo, kept in memory until submit: the bytes are what the create call streams. */
private class PickedPhoto(val name: String, val bytes: ByteArray)

/**
 * The five-step ad wizard, in the Flutter order: section, specs, photos, price, review. Each step gates the next through
 * [ClassifiedDraft.validate]; the review step is the only place that submits, so a half-filled draft never reaches the
 * server as a listing.
 */
@Composable
fun ClassifiedsWizard(env: ClassifiedsEnv) {
    var step by remember { mutableStateOf(WizardStep.Section) }
    var draft by remember { mutableStateOf(ClassifiedDraft()) }
    var photos by remember { mutableStateOf<List<PickedPhoto>>(emptyList()) }
    var problem by remember { mutableStateOf<WizardProblem?>(null) }
    var busy by remember { mutableStateOf(false) }
    var notice by remember { mutableStateOf<String?>(null) }
    var noticeTone by remember { mutableStateOf(AzmnTone.Danger) }
    // FIX-CLSPUBLISH-01: the create and publish keys live in one state object so a failed publish keeps the draft and
    // the key that made it; the next tap publishes that draft instead of creating a second ad.
    val submit = remember { ClassifiedsSubmitState() }
    var confirmExit by remember { mutableStateOf(false) }
    var governorateOpen by remember { mutableStateOf(false) }
    var categoryOpen by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    val taxonomy = rememberLoad(Unit) { env.api.classifiedTaxonomy(env.installationId) }
    val governorates = rememberLoad(Unit) { env.api.classifiedGovernorates(env.installationId) }
    val sections = (taxonomy.first.value as? Load.Ready)?.value

    Column(Modifier.fillMaxSize().background(AzmnColors.background)) {
        // FIX-WIZARD-EXIT-01: leaving used to throw the draft away on one tap. Back now walks the steps back, and the
        // only way out of the wizard asks first while anything has been typed.
        fun back() {
            when {
                step != WizardStep.Section -> step = WizardStep.entries[step.ordinal - 1]
                draft == ClassifiedDraft() -> env.nav.back()
                else -> confirmExit = true
            }
        }
        BackHandler { back() }
        ClassifiedsHeader(title = stringResource(R.string.classifieds_new_ad), onBack = { back() })
        TransientNotice(notice, noticeTone) { notice = null }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = AzmnSpacing.screen)) {
            Text(stepTitle(step), style = AzmnType.section.toTextStyle(), color = AzmnColors.primaryDark)
            Spacer(Modifier.height(AzmnSpacing.sm))
            when (step) {
                WizardStep.Section -> {
                    ChoiceField(
                        label = stringResource(R.string.classifieds_pick_section),
                        value = draft.section?.slug,
                        options = ClassifiedSection.entries.map { section ->
                            val label = sections?.sections?.firstOrNull { it.slug.value == section.slug }?.label ?: section.slug
                            section.slug to label
                        },
                        onPick = { slug -> draft = draft.copy(section = ClassifiedSection.of(slug), category = null) },
                    )
                    val chosen = draft.section
                    if (chosen != null) {
                        val categories = sections?.sections?.firstOrNull { it.slug.value == chosen.slug }?.categories.orEmpty()
                        ChoiceField(
                            label = stringResource(R.string.classifieds_pick_category),
                            value = draft.category,
                            options = categories.map { it.slug to it.label },
                            onPick = { draft = draft.copy(category = it) },
                        )
                    }
                }

                WizardStep.Specs -> SpecsStep(draft, sections) { draft = it }

                WizardStep.Photos -> {
                    Text(
                        stringResource(R.string.classifieds_photos_count, photos.size, ClassifiedDraft.MIN_PHOTOS),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.textSecondary,
                    )
                    AzmnSecondaryButton(
                        label = stringResource(R.string.classifieds_add_photo),
                        enabled = photos.size < ClassifiedDraft.MAX_PHOTOS,
                        onClick = {
                            env.requestPhoto { bytes, name ->
                                if (photos.size < ClassifiedDraft.MAX_PHOTOS) {
                                    photos = photos + PickedPhoto(name, bytes)
                                } else {
                                    notice = env.text(R.string.classifieds_max_reached)
                                    noticeTone = AzmnTone.Warning
                                }
                            }
                        },
                    )
                    for (photo in photos) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xxs),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(photo.name, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textPrimary, modifier = Modifier.weight(1f))
                            Text(
                                text = stringResource(R.string.classifieds_action_remove),
                                modifier = Modifier.clickable { photos = photos - photo },
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.error,
                            )
                        }
                    }
                }

                WizardStep.Price -> {
                    AzmnField(
                        value = draft.price,
                        onValueChange = { draft = draft.copy(price = it.filter { c -> c.isDigit() || c == '.' }) },
                        label = stringResource(R.string.price_egp),
                        keyboardType = androidx.compose.ui.text.input.KeyboardType.Number,
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(vertical = AzmnSpacing.xs),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(stringResource(R.string.classifieds_negotiable), style = AzmnType.body.toTextStyle(), modifier = Modifier.weight(1f))
                        Switch(checked = draft.negotiable, onCheckedChange = { draft = draft.copy(negotiable = it) })
                    }
                    val list = (governorates.first.value as? Load.Ready)?.value?.items.orEmpty()
                    ChoiceField(
                        label = stringResource(R.string.classifieds_governorate),
                        value = draft.governorateId?.toString(),
                        options = list.map { it.id.toString() to it.nameAr },
                        onPick = { draft = draft.copy(governorateId = it?.toIntOrNull()) },
                    )
                    AzmnField(value = draft.area, onValueChange = { draft = draft.copy(area = it) }, label = stringResource(R.string.classifieds_area))
                }

                WizardStep.Review -> {
                    AzmnCard(padding = AzmnSpacing.md) {
                        Column {
                            Text(draft.title, style = AzmnType.cardTitle.toTextStyle(), color = AzmnColors.textPrimary)
                            Text(AzmnMoney.egp(draft.pricePiasters), style = AzmnType.price.toTextStyle(), color = AzmnColors.primary)
                            Text(draft.description, style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                            Text(
                                stringResource(R.string.classifieds_photos_count, photos.size, ClassifiedDraft.MIN_PHOTOS),
                                style = AzmnType.caption.toTextStyle(),
                                color = AzmnColors.textSecondary,
                            )
                            Text(stringResource(R.string.classifieds_review_note), style = AzmnType.caption.toTextStyle(), color = AzmnColors.textSecondary)
                        }
                    }
                    val warning = sections?.safetyWarning
                    if (warning != null) {
                        AzmnNotice(message = warning, tone = AzmnTone.Warning, title = stringResource(R.string.classifieds_safety_title))
                    }
                }
            }
            Spacer(Modifier.height(AzmnSpacing.xl))
        }
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(AzmnColors.surface)
                .padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.sm),
            horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            if (step != WizardStep.Section) {
                Box(Modifier.weight(1f)) {
                    AzmnSecondaryButton(label = stringResource(R.string.classifieds_back), enabled = !busy, onClick = {
                        problem = null
                        step = WizardStep.entries[step.ordinal - 1]
                    })
                }
            }
            Box(Modifier.weight(2f)) {
                AzmnPrimaryButton(
                    label = if (step == WizardStep.Review) stringResource(R.string.classifieds_submit) else stringResource(R.string.classifieds_next),
                    loading = busy,
                    onClick = {
                        val blocking = draft.validate(step, photos.size)
                        problem = blocking
                        if (blocking != null) return@AzmnPrimaryButton
                        if (step != WizardStep.Review) {
                            step = WizardStep.entries[step.ordinal + 1]
                            return@AzmnPrimaryButton
                        }
                        val price = draft.pricePiasters
                        val governorate = draft.governorateId
                        val section = draft.section
                        val category = draft.category
                        if (price == null || governorate == null || section == null || category == null) return@AzmnPrimaryButton
                        busy = true
                        scope.launch {
                            val files = mutableListOf<File>()
                            try {
                                for (photo in photos) files += env.photoFile(photo.bytes, photo.name)
                                val draftId = submit.createdId
                                val created = if (draftId != null) null else env.api.createClassifiedListing(
                                    section = section.slug,
                                    category = category,
                                    title = draft.title.trim(),
                                    description = draft.description.trim(),
                                    pricePiasters = price,
                                    governorateId = governorate,
                                    area = draft.area.trim(),
                                    specsJson = draft.specsJson(),
                                    negotiable = draft.negotiable,
                                    photos = files,
                                    idempotencyKey = submit.submitKey,
                                )
                                // COMPILEFIX-01: the created listing's id is a UUID; the retry state keeps it as text.
                                created?.let { submit.onCreated(it.id.toString()) }
                                val listingId: String? = created?.id?.toString() ?: submit.createdId
                                // A retry of a draft that no longer exists cannot publish; the seller stays on the
                                // screen with the notice below instead of the coroutine dying on a null.
                                if (listingId == null) return@launch
                                val published = env.api.publishClassifiedListing(UUID.fromString(listingId), submit.publishKey)
                                submit.onPublished()
                                env.nav.mine()
                                notice = env.text(if (published.reviewRequired) R.string.classifieds_published_review else R.string.classifieds_published_live)
                                noticeTone = AzmnTone.Success
                            } catch (refused: eg.edmn.azmn.core.session.AuthFailure) {
                                notice = env.text(errorStringId(refused.code))
                                noticeTone = AzmnTone.Danger
                            } finally {
                                for (file in files) file.delete()
                                busy = false
                            }
                        }
                    },
                )
            }
        }
        problem?.let { blocking ->
            AzmnNotice(
                message = problemText(blocking),
                tone = AzmnTone.Danger,
                modifier = Modifier.padding(horizontal = AzmnSpacing.screen, vertical = AzmnSpacing.xs),
            )
        }
    }
    if (confirmExit) {
        AlertDialog(
            onDismissRequest = { confirmExit = false },
            title = { Text(stringResource(R.string.classifieds_new_ad)) },
            text = { Text(stringResource(R.string.classifieds_discard_draft_confirm)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmExit = false
                    env.nav.back()
                }) { Text(stringResource(R.string.exit)) }
            },
            dismissButton = {
                TextButton(onClick = { confirmExit = false }) { Text(stringResource(R.string.cancel)) }
            },
        )
    }
}

@Composable
private fun stepTitle(step: WizardStep): String = when (step) {
    WizardStep.Section -> stringResource(R.string.classifieds_step_section)
    WizardStep.Specs -> stringResource(R.string.classifieds_step_details)
    WizardStep.Photos -> stringResource(R.string.classifieds_step_photos)
    WizardStep.Price -> stringResource(R.string.classifieds_step_price)
    WizardStep.Review -> stringResource(R.string.classifieds_step_review)
}


/** The detail step: vehicle fields or property fields, exactly the set the server validates for that section. */
@Composable
private fun SpecsStep(
    draft: ClassifiedDraft,
    taxonomy: GetClassifiedTaxonomy200Response?,
    onChange: (ClassifiedDraft) -> Unit,
) {
    AzmnField(value = draft.title, onValueChange = { onChange(draft.copy(title = it)) }, label = stringResource(R.string.classifieds_title_field), maxLength = 80)
    AzmnField(
        value = draft.description,
        onValueChange = { onChange(draft.copy(description = it)) },
        label = stringResource(R.string.classifieds_description),
        singleLine = false,
        supporting = stringResource(R.string.classifieds_description_hint),
    )
    if (draft.isVehicles) {
        ChoiceField(
            label = stringResource(R.string.classifieds_brand),
            value = draft.brand,
            options = ClassifiedOptions.brands.map { it to brandLabel(it) },
            onPick = { onChange(draft.copy(brand = it)) },
        )
        AzmnField(value = draft.model, onValueChange = { onChange(draft.copy(model = it)) }, label = stringResource(R.string.classifieds_model))
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            Box(Modifier.weight(1f)) {
                AzmnField(value = draft.year, onValueChange = { onChange(draft.copy(year = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_year_from), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
            }
            Box(Modifier.weight(1f)) {
                AzmnField(value = draft.mileage, onValueChange = { onChange(draft.copy(mileage = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_mileage_max), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
            }
        }
        ChoiceField(label = stringResource(R.string.classifieds_transmission), value = draft.transmission, options = ClassifiedOptions.transmissions.map { it to transmissionLabel(it) }, onPick = { onChange(draft.copy(transmission = it)) })
        ChoiceField(label = stringResource(R.string.classifieds_fuel), value = draft.fuel, options = ClassifiedOptions.fuels.map { it to fuelLabel(it) }, onPick = { onChange(draft.copy(fuel = it)) })
        ChoiceField(label = stringResource(R.string.classifieds_condition), value = draft.condition, options = ClassifiedOptions.conditions.map { it to conditionLabel(it) }, onPick = { onChange(draft.copy(condition = it)) })
        AzmnField(value = draft.engineCc, onValueChange = { onChange(draft.copy(engineCc = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_engine_cc), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
        AzmnField(value = draft.color, onValueChange = { onChange(draft.copy(color = it)) }, label = stringResource(R.string.classifieds_color))
        AzmnField(value = draft.owners, onValueChange = { onChange(draft.copy(owners = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_owners_count), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
        AzmnField(value = draft.license, onValueChange = { onChange(draft.copy(license = it)) }, label = stringResource(R.string.classifieds_license_valid_until), supporting = stringResource(R.string.classifieds_optional))
    } else {
        ChoiceField(label = stringResource(R.string.classifieds_listing_kind), value = draft.listingKind, options = ClassifiedOptions.listingKinds.map { it to listingKindLabel(it) }, onPick = { onChange(draft.copy(listingKind = it)) })
        ChoiceField(label = stringResource(R.string.classifieds_property_type), value = draft.propertyType, options = ClassifiedOptions.propertyTypes.map { it to propertyLabel(it) }, onPick = { onChange(draft.copy(propertyType = it)) })
        AzmnField(value = draft.areaSqm, onValueChange = { onChange(draft.copy(areaSqm = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_area_sqm), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
        Row(horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            Box(Modifier.weight(1f)) {
                AzmnField(value = draft.rooms, onValueChange = { onChange(draft.copy(rooms = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_rooms), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
            }
            Box(Modifier.weight(1f)) {
                AzmnField(value = draft.bathrooms, onValueChange = { onChange(draft.copy(bathrooms = it.filter(Char::isDigit))) }, label = stringResource(R.string.classifieds_bathrooms), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
            }
        }
        AzmnField(value = draft.floor, onValueChange = { onChange(draft.copy(floor = it)) }, label = stringResource(R.string.classifieds_floor))
        ChoiceField(label = stringResource(R.string.classifieds_finishing), value = draft.finishing, options = ClassifiedOptions.finishings.map { it to finishingLabel(it) }, onPick = { onChange(draft.copy(finishing = it)) })
        ChoiceField(label = stringResource(R.string.furnished_yes), value = draft.furnished, options = ClassifiedOptions.furnished.map { it to furnishedLabel(it) }, onPick = { onChange(draft.copy(furnished = it)) })
        ChoiceField(label = stringResource(R.string.payment_method), value = draft.paymentMethod, options = ClassifiedOptions.paymentMethods.map { it to paymentLabel(it) }, onPick = { onChange(draft.copy(paymentMethod = it)) })
        if (draft.paymentMethod == "INSTALLMENT") {
            AzmnField(value = draft.downPayment, onValueChange = { onChange(draft.copy(downPayment = it.filter { c -> c.isDigit() || c == '.' })) }, label = stringResource(R.string.classifieds_down_payment), keyboardType = androidx.compose.ui.text.input.KeyboardType.Number)
        }
        AzmnField(value = draft.compound, onValueChange = { onChange(draft.copy(compound = it)) }, label = stringResource(R.string.classifieds_compound), supporting = stringResource(R.string.classifieds_optional))
    }
}
