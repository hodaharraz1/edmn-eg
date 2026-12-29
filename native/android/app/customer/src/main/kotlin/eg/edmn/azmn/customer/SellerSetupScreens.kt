package eg.edmn.azmn.customer

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import eg.edmn.azmn.core.design.AzmnCard
import eg.edmn.azmn.core.design.AzmnCheckboxRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnKeyValue
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnNotice
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSecondaryButton
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnStatusChip
import eg.edmn.azmn.core.design.AzmnTone
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.IdentityStatus
import eg.edmn.azmn.core.network.api.models.ListGovernorates200ResponseItemsInner
import eg.edmn.azmn.core.network.api.models.SaveSellerApplicationBusinessRequest
import eg.edmn.azmn.core.network.api.models.SaveSellerApplicationIdentityRequest
import eg.edmn.azmn.core.network.api.models.SellerApplication
import eg.edmn.azmn.core.network.api.models.StartSellerApplicationRequest
import eg.edmn.azmn.core.network.api.models.SubmitSellerApplicationRequest
import eg.edmn.azmn.core.network.governorates
import eg.edmn.azmn.core.network.myIdentity
import eg.edmn.azmn.core.network.saveSellerApplicationBusiness
import eg.edmn.azmn.core.network.saveSellerApplicationIdentity
import eg.edmn.azmn.core.network.saveSellerApplicationStore
import eg.edmn.azmn.core.network.sellerApplication
import eg.edmn.azmn.core.network.startSellerApplication
import eg.edmn.azmn.core.network.submitSellerApplication
import eg.edmn.azmn.core.network.submitIdentity
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/**
 * Opening a store. The server decides which step is still open, so the screen draws the checklist it returns and only
 * offers a form the seller may still fill. Identity photos, the commercial registration document and the payout account
 * are not in this package (they are uploads); the checklist says so and the store step is the last form here.
 */
@Composable
fun SellerApplicationScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var application by remember { mutableStateOf<SellerApplication?>(null) }
    var provinces by remember { mutableStateOf<List<ListGovernorates200ResponseItemsInner>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    var notice by remember { mutableStateOf<Int?>(null) }
    var busy by remember { mutableStateOf(false) }
    // One key per store step and one for the submission: a retry must not send either twice.
    val storeIntent = remember { MoneyIntent() }
    val submitIntent = remember { MoneyIntent() }

    suspend fun load() {
        failure = null
        try {
            application = state.api.sellerApplication()
            if (provinces.isEmpty()) provinces = state.api.governorates(state.installationId()).items
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        } finally {
            loaded = true
        }
    }

    LaunchedEffect(Unit) { load() }

    // The keyed form is declared first on purpose: a local function is not visible above its own declaration, so a
    // shorthand written above it would call itself instead of this one.
    fun run(intent: MoneyIntent?, block: suspend () -> SellerApplication) {
        busy = true
        notice = null
        scope.launch {
            try {
                application = block()
                intent?.onSuccess()
            } catch (refused: AuthFailure) {
                intent?.onFailure(refused.code)
                notice = errorText(refused.code)
            } catch (_: Exception) {
                intent?.onFailure("network")
                notice = R.string.error_network
            } finally {
                busy = false
            }
        }
    }

    // Reads keep no key; the return type is spelled out so the overload does not depend on its own inference.
    fun run(block: suspend () -> SellerApplication): Unit = run(null, block)

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.become_seller), help = stringResource(R.string.become_seller_help))
        }
        val current = application
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            !loaded -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                notice?.let { AzmnNotice(message = stringResource(it), tone = AzmnTone.Info) }
                val seller = current?.seller
                if (seller == null) {
                    AzmnMessageState(
                        title = stringResource(R.string.not_seller_title),
                        body = stringResource(R.string.become_seller_body),
                    )
                    AzmnPrimaryButton(
                        label = stringResource(R.string.seller_individual),
                        modifier = Modifier.fillMaxWidth(),
                        loading = busy,
                        enabled = !busy,
                        onClick = {
                            run {
                                state.api.startSellerApplication(
                                    StartSellerApplicationRequest(StartSellerApplicationRequest.Type.INDIVIDUAL),
                                )
                            }
                        },
                    )
                    AzmnPrimaryButton(
                        label = stringResource(R.string.seller_business),
                        modifier = Modifier.fillMaxWidth(),
                        loading = busy,
                        enabled = !busy,
                        onClick = {
                            run {
                                state.api.startSellerApplication(
                                    StartSellerApplicationRequest(StartSellerApplicationRequest.Type.BUSINESS),
                                )
                            }
                        },
                    )
                } else {
                    AzmnCard {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                if (seller.type == "BUSINESS") {
                                    stringResource(R.string.seller_business)
                                } else {
                                    stringResource(R.string.seller_individual)
                                },
                                style = AzmnType.cardTitle.toTextStyle(),
                                color = AzmnColors.textPrimary,
                                modifier = Modifier.weight(1f),
                            )
                            AzmnStatusChip(
                                label = sellerStatusLabel(seller.status)?.let { stringResource(it) } ?: seller.status,
                                tone = sellerStatusTone(seller.status),
                            )
                        }
                        seller.statusReason?.let {
                            Text(it, style = AzmnType.secondary.toTextStyle(), color = AzmnColors.textSecondary)
                        }
                    }

                    AzmnSectionHeader(stringResource(R.string.seller_center))
                    AzmnCard {
                        current.checklist.forEach { step ->
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    step.label,
                                    style = AzmnType.body.toTextStyle(),
                                    color = AzmnColors.textPrimary,
                                    modifier = Modifier.weight(1f),
                                )
                                AzmnStatusChip(
                                    label = if (step.ok) stringResource(R.string.saved) else stringResource(R.string.unavailable),
                                    tone = if (step.ok) AzmnTone.Success else AzmnTone.Warning,
                                )
                            }
                        }
                    }

                    if (seller.editable) {
                        ApplicationIdentityForm(
                            seller = seller,
                            provinces = provinces,
                            busy = busy,
                            onSave = { request ->
                                run { state.api.saveSellerApplicationIdentity(request) }
                            },
                        )
                        if (seller.type == "BUSINESS") {
                            ApplicationBusinessForm(
                                seller = seller,
                                busy = busy,
                                onSave = { request ->
                                    run { state.api.saveSellerApplicationBusiness(request) }
                                },
                            )
                        }
                        ApplicationStoreForm(
                            seller = seller,
                            provinces = provinces,
                            busy = busy,
                            onSave = { name, address, governorate, description, phone ->
                                run(storeIntent) {
                                    state.api.saveSellerApplicationStore(
                                        name = name,
                                        returnAddress = address,
                                        returnGovernorateId = governorate,
                                        description = description.ifBlank { null },
                                        supportPhone = phone.ifBlank { null },
                                        idempotencyKey = storeIntent.key,
                                    )
                                }
                            },
                        )
                        var agreed by remember { mutableStateOf(false) }
                        AzmnCheckboxRow(
                            checked = agreed,
                            onCheckedChange = { agreed = it },
                            label = stringResource(R.string.seller_terms_note),
                        )
                        AzmnPrimaryButton(
                            label = stringResource(R.string.confirm),
                            modifier = Modifier.fillMaxWidth(),
                            loading = busy,
                            enabled = agreed && !busy,
                            onClick = {
                                run(submitIntent) {
                                    state.api.submitSellerApplication(
                                        SubmitSellerApplicationRequest(SubmitSellerApplicationRequest.AcceptAgreement.`true`),
                                        submitIntent.key,
                                    )
                                }
                            },
                        )
                    } else {
                        AzmnNotice(message = stringResource(R.string.seller_web_only_note), tone = AzmnTone.Info)
                    }
                }
            }
        }
    }
}

@Composable
private fun ApplicationIdentityForm(
    seller: eg.edmn.azmn.core.network.api.models.SellerApplicationSeller,
    provinces: List<ListGovernorates200ResponseItemsInner>,
    busy: Boolean,
    onSave: (SaveSellerApplicationIdentityRequest) -> Unit,
) {
    var legalName by remember(seller.legalName) { mutableStateOf(seller.legalName.orEmpty()) }
    var nationalId by remember { mutableStateOf("") }
    var mobile by remember(seller.mobile) { mutableStateOf(seller.mobile.orEmpty()) }
    var email by remember(seller.email) { mutableStateOf(seller.email.orEmpty()) }
    var address by remember(seller.addressLine) { mutableStateOf(seller.addressLine.orEmpty()) }
    var city by remember(seller.city) { mutableStateOf(seller.city.orEmpty()) }
    var governorate by remember(seller.governorateId) { mutableStateOf(seller.governorateId) }

    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.identity_title))
        AzmnField(value = legalName, onValueChange = { legalName = it }, label = stringResource(R.string.recipient_hint))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = nationalId,
            onValueChange = { nationalId = azmnLatinDigits(it) },
            label = stringResource(R.string.id_front),
            maxLength = 14,
            keyboardType = KeyboardType.Number,
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = mobile,
            onValueChange = { mobile = azmnLatinDigits(it) },
            label = stringResource(R.string.phone_only_hint),
            keyboardType = KeyboardType.Phone,
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = email,
            onValueChange = { email = it },
            label = stringResource(R.string.identifier_label),
            keyboardType = KeyboardType.Email,
        )
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = address, onValueChange = { address = it }, label = stringResource(R.string.shipping_address))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = city, onValueChange = { city = it }, label = stringResource(R.string.store_description))
        Spacer(Modifier.height(AzmnSpacing.xs))
        GovernoratePicker(provinces, governorate) { governorate = it }
        Spacer(Modifier.height(AzmnSpacing.sm))
        AzmnPrimaryButton(
            label = stringResource(R.string.save),
            modifier = Modifier.fillMaxWidth(),
            loading = busy,
            enabled = !busy &&
                legalName.trim().length >= 3 &&
                nationalId.trim().length == 14 &&
                mobile.trim().length >= 10 &&
                email.contains("@") &&
                address.trim().length >= 5 &&
                city.trim().isNotBlank() &&
                governorate != null,
            onClick = {
                onSave(
                    SaveSellerApplicationIdentityRequest(
                        type = if (seller.type == "BUSINESS") {
                            SaveSellerApplicationIdentityRequest.Type.BUSINESS
                        } else {
                            SaveSellerApplicationIdentityRequest.Type.INDIVIDUAL
                        },
                        legalName = legalName.trim(),
                        nationalId = nationalId.trim(),
                        mobile = mobile.trim(),
                        email = email.trim(),
                        addressLine = address.trim(),
                        city = city.trim(),
                        governorateId = governorate ?: 0,
                    ),
                )
            },
        )
    }
}

@Composable
private fun ApplicationBusinessForm(
    seller: eg.edmn.azmn.core.network.api.models.SellerApplicationSeller,
    busy: Boolean,
    onSave: (SaveSellerApplicationBusinessRequest) -> Unit,
) {
    var legalName by remember(seller.businessLegalName) { mutableStateOf(seller.businessLegalName.orEmpty()) }
    var address by remember(seller.businessAddress) { mutableStateOf(seller.businessAddress.orEmpty()) }
    var representative by remember(seller.authorizedRepresentative) { mutableStateOf(seller.authorizedRepresentative.orEmpty()) }
    var registration by remember { mutableStateOf("") }
    var tax by remember { mutableStateOf("") }

    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.seller_business))
        AzmnField(value = legalName, onValueChange = { legalName = it }, label = stringResource(R.string.business_name))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = address, onValueChange = { address = it }, label = stringResource(R.string.business_address))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = representative, onValueChange = { representative = it }, label = stringResource(R.string.authorized_representative))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = registration, onValueChange = { registration = it }, label = stringResource(R.string.commercial_registration))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = tax, onValueChange = { tax = it }, label = stringResource(R.string.tax_registration))
        Spacer(Modifier.height(AzmnSpacing.sm))
        AzmnPrimaryButton(
            label = stringResource(R.string.save),
            modifier = Modifier.fillMaxWidth(),
            loading = busy,
            enabled = !busy && legalName.trim().length >= 3 && address.trim().length >= 5 && representative.trim().length >= 3,
            onClick = {
                onSave(
                    SaveSellerApplicationBusinessRequest(
                        businessLegalName = legalName.trim(),
                        businessAddress = address.trim(),
                        authorizedRepresentative = representative.trim(),
                        commercialRegistrationNo = registration.trim(),
                        taxRegistrationNo = tax.trim(),
                    ),
                )
            },
        )
    }
}

@Composable
private fun ApplicationStoreForm(
    seller: eg.edmn.azmn.core.network.api.models.SellerApplicationSeller,
    provinces: List<ListGovernorates200ResponseItemsInner>,
    busy: Boolean,
    onSave: (String, String, Int, String, String) -> Unit,
) {
    var name by remember { mutableStateOf(seller.store?.name.orEmpty()) }
    var address by remember { mutableStateOf(seller.store?.returnAddress.orEmpty()) }
    var governorate by remember(seller.governorateId) { mutableStateOf(seller.governorateId) }
    var description by remember { mutableStateOf("") }
    var phone by remember(seller.mobile) { mutableStateOf(seller.mobile.orEmpty()) }

    AzmnCard {
        AzmnSectionHeader(stringResource(R.string.store_settings))
        AzmnField(value = name, onValueChange = { name = it }, label = stringResource(R.string.store_name))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = address, onValueChange = { address = it }, label = stringResource(R.string.shipping_address))
        Spacer(Modifier.height(AzmnSpacing.xs))
        GovernoratePicker(provinces, governorate) { governorate = it }
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(value = description, onValueChange = { description = it }, label = stringResource(R.string.store_description))
        Spacer(Modifier.height(AzmnSpacing.xs))
        AzmnField(
            value = phone,
            onValueChange = { phone = azmnLatinDigits(it) },
            label = stringResource(R.string.phone_only_hint),
            keyboardType = KeyboardType.Phone,
        )
        Spacer(Modifier.height(AzmnSpacing.sm))
        AzmnPrimaryButton(
            label = stringResource(R.string.save),
            modifier = Modifier.fillMaxWidth(),
            loading = busy,
            enabled = !busy && name.trim().length >= 2 && address.trim().length >= 5 && governorate != null,
            onClick = { onSave(name.trim(), address.trim(), governorate ?: 0, description.trim(), phone.trim()) },
        )
    }
}

/** The governorates as the server lists them: a row of names, the picked one in the brand colour. */
@Composable
internal fun GovernoratePicker(
    provinces: List<ListGovernorates200ResponseItemsInner>,
    selected: Int?,
    onSelect: (Int) -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
    ) {
        provinces.forEach { province ->
            Text(
                eg.edmn.azmn.core.design.AzmnLocale.pick(province.nameAr, province.nameEn),
                style = AzmnType.bodyStrong.toTextStyle(),
                color = if (province.id == selected) AzmnColors.primary else AzmnColors.textSecondary,
                modifier = Modifier.clickable { onSelect(province.id) },
            )
        }
    }
}

/**
 * The National ID check (Flutter's `IdentityScreen`, `seller_setup_screens.dart:52-150`): the status as the server holds
 * it and, while the server still takes a submission, the form: the legal name, the 14-digit number and both photos.
 * Every buyer needs it approved before ordering, paying or withdrawing, not only a seller.
 */
@Composable
fun IdentityScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var identity by remember { mutableStateOf<IdentityStatus?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var sent by remember { mutableStateOf(false) }

    suspend fun load() {
        failure = null
        try {
            identity = state.api.myIdentity()
        } catch (refused: AuthFailure) {
            failure = refused.code ?: "network"
        } catch (_: Exception) {
            failure = "network"
        }
    }

    LaunchedEffect(Unit) { load() }

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.identity_title), help = stringResource(R.string.identity_title_help))
        }
        val current = identity
        when {
            failure != null -> AzmnMessageState(
                title = stringResource(R.string.state_error_title),
                body = stringResource(errorText(failure)),
                actionLabel = stringResource(R.string.retry),
                onAction = { scope.launch { load() } },
            )
            current == null -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { AzmnLoading() }
            else -> Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(AzmnSpacing.screen),
                verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
            ) {
                if (sent) AzmnNotice(message = stringResource(R.string.sent_for_review), tone = AzmnTone.Success)
                AzmnCard {
                    AzmnStatusChip(label = stringResource(identityLabel(current.status)), tone = identityTone(current.status))
                    current.legalName?.let { AzmnKeyValue(stringResource(R.string.recipient_hint), it) }
                    current.last4?.let {
                        Text(
                            stringResource(R.string.identity_last4, it),
                            style = AzmnType.secondary.toTextStyle(),
                            color = AzmnColors.textSecondary,
                        )
                    }
                    current.reason?.let { AzmnKeyValue(stringResource(R.string.seller_more_info), it) }
                }
                AzmnNotice(message = stringResource(R.string.identity_why), tone = AzmnTone.Info)
                if (identityTakesSubmission(current.status)) {
                    IdentityForm(state) {
                        sent = true
                        scope.launch { load() }
                    }
                }
            }
        }
    }
}

/** The statuses in which the server accepts a new submission (Flutter's `canSubmit`). */
internal fun identityTakesSubmission(status: String): Boolean =
    status.uppercase() in setOf("INCOMPLETE", "MORE_INFO_REQUIRED", "REVERIFICATION_REQUIRED")

/** Flutter's rules, checked before anything is sent: a name of three words or more, and exactly 14 digits. */
internal fun identityFormErrors(legalName: String, nationalId: String): Set<String> = buildSet {
    if (legalName.trim().split(Regex("\\s+")).filter { it.isNotEmpty() }.size < 3) add("name")
    if (!Regex("^[0-9]{14}$").matches(azmnLatinDigits(nationalId.trim()))) add("number")
}

@Composable
private fun IdentityForm(state: AppState, onSent: () -> Unit) {
    val scope = rememberCoroutineScope()
    var legalName by remember { mutableStateOf("") }
    var nationalId by remember { mutableStateOf("") }
    var front by remember { mutableStateOf<PickedFile?>(null) }
    var back by remember { mutableStateOf<PickedFile?>(null) }
    var errors by remember { mutableStateOf<Set<String>>(emptySet()) }
    var problem by remember { mutableStateOf<String?>(null) }
    var sending by remember { mutableStateOf(false) }
    val intent = remember { MoneyIntent() }
    val pickFront = rememberPhotoPicker { front = it }
    val pickBack = rememberPhotoPicker { back = it }

    AzmnSectionHeader(stringResource(R.string.identity_title))
    AzmnCard {
        Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm)) {
            AzmnField(
                value = legalName,
                onValueChange = { legalName = it },
                label = stringResource(R.string.legal_name_hint),
                enabled = !sending,
                isError = "name" in errors,
                supporting = if ("name" in errors) stringResource(R.string.legal_name_hint) else null,
                maxLength = 150,
            )
            AzmnField(
                value = nationalId,
                onValueChange = { nationalId = azmnLatinDigits(it).filter { char -> char.isDigit() } },
                label = stringResource(R.string.national_id_hint),
                enabled = !sending,
                isError = "number" in errors,
                supporting = if ("number" in errors) stringResource(R.string.national_id_hint) else null,
                maxLength = 14,
                keyboardType = KeyboardType.Number,
            )
            IdentityPhotoRow(stringResource(R.string.id_front), front, !sending) { pickFront.gallery() }
            IdentityPhotoRow(stringResource(R.string.id_back), back, !sending) { pickBack.gallery() }
            problem?.let { AzmnNotice(message = stringResource(errorText(it)), tone = AzmnTone.Danger) }
            AzmnPrimaryButton(
                label = stringResource(R.string.submit_for_review),
                loading = sending,
                enabled = !sending,
                onClick = {
                    errors = identityFormErrors(legalName, nationalId)
                    if (errors.isNotEmpty()) return@AzmnPrimaryButton
                    val frontFile = front
                    val backFile = back
                    if (frontFile == null || backFile == null) {
                        problem = "validation"
                        return@AzmnPrimaryButton
                    }
                    sending = true
                    problem = null
                    scope.launch {
                        try {
                            state.api.submitIdentity(
                                legalName = legalName.trim().replace(Regex("\\s+"), " "),
                                nationalId = azmnLatinDigits(nationalId.trim()),
                                front = frontFile.bytes,
                                back = backFile.bytes,
                                idempotencyKey = intent.key,
                            )
                            intent.onSuccess()
                            onSent()
                        } catch (refused: AuthFailure) {
                            intent.onFailure(refused.code)
                            problem = refused.code ?: "network"
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (_: Exception) {
                            problem = "network"
                        }
                        sending = false
                    }
                },
            )
        }
    }
}

@Composable
private fun IdentityPhotoRow(label: String, file: PickedFile?, enabled: Boolean, onPick: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(AzmnSpacing.xxs)) {
        Text(label, style = AzmnType.bodyStrong.toTextStyle(), color = AzmnColors.textPrimary)
        Text(
            file?.name ?: stringResource(R.string.pick_image),
            style = AzmnType.secondary.toTextStyle(),
            color = if (file == null) AzmnColors.textSecondary else AzmnColors.textPrimary,
        )
        AzmnSecondaryButton(label = stringResource(R.string.pick_image), enabled = enabled, onClick = onPick)
    }
}
