package eg.edmn.azmn.customer

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardType
import eg.edmn.azmn.core.design.azmnLatinDigits
import eg.edmn.azmn.core.design.AzmnBackButton
import eg.edmn.azmn.core.design.AzmnCheckboxRow
import eg.edmn.azmn.core.design.AzmnColors
import eg.edmn.azmn.core.design.AzmnField
import eg.edmn.azmn.core.design.AzmnLoading
import eg.edmn.azmn.core.design.AzmnMessageState
import eg.edmn.azmn.core.design.AzmnPrimaryButton
import eg.edmn.azmn.core.design.AzmnRadii
import eg.edmn.azmn.core.design.AzmnSectionHeader
import eg.edmn.azmn.core.design.AzmnSpacing
import eg.edmn.azmn.core.design.AzmnType
import eg.edmn.azmn.core.design.toTextStyle
import eg.edmn.azmn.core.network.api.models.CreateAddressRequest
import eg.edmn.azmn.core.network.api.models.ListGovernorates200ResponseItemsInner
import eg.edmn.azmn.core.network.addresses
import eg.edmn.azmn.core.network.createAddress
import eg.edmn.azmn.core.network.governorates
import eg.edmn.azmn.core.session.AuthFailure
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch
import java.util.UUID

/**
 * The address the form just created, so checkout opens with it selected once the form closes. The checkout screen
 * leaves composition while the form is open, so its own remembered choice is gone when it comes back.
 */
object AddressHandoff {
    var createdId: UUID? = null
}

/**
 * A new delivery address. The governorate is a picker, not free text: shipping is priced by its id. Everything the
 * server needs is validated here first, so a save either works or says which field to fix.
 *
 * Editing and deleting a saved address live in the account package; this screen exists because checkout cannot be a
 * dead end for a buyer who has no address yet.
 */
@Composable
fun AddressFormScreen(state: AppState, nav: AzmnNavigator) {
    val scope = rememberCoroutineScope()
    var provinces by remember { mutableStateOf<List<ListGovernorates200ResponseItemsInner>>(emptyList()) }
    var provinceId by remember { mutableStateOf<Int?>(null) }
    var label by remember { mutableStateOf("") }
    var recipient by remember { mutableStateOf("") }
    var phone by remember { mutableStateOf("") }
    var city by remember { mutableStateOf("") }
    var district by remember { mutableStateOf("") }
    var street by remember { mutableStateOf("") }
    var building by remember { mutableStateOf("") }
    var floor by remember { mutableStateOf("") }
    var apartment by remember { mutableStateOf("") }
    var landmark by remember { mutableStateOf("") }
    var isDefault by remember { mutableStateOf(false) }
    var saving by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    // One key for this address: a retry after a lost response must not save the same address twice.
    val saveIntent = remember { MoneyIntent() }
    var tried by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        provinces = try {
            state.api.governorates(state.installationId()).items
        } catch (_: Exception) {
            emptyList()
        }
    }

    val phoneOk = phone.trim().matches(Regex("^01[0125][0-9]{8}$"))
    val streetOk = street.trim().length >= 3

    Column(Modifier.fillMaxSize()) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AzmnBackButton(onBack = { nav.pop() })
            ScreenTitle(stringResource(R.string.add_address), help = stringResource(R.string.add_address_help))
        }
        LazyColumn(
            Modifier.fillMaxSize(),
            contentPadding = PaddingValues(AzmnSpacing.screen),
            verticalArrangement = Arrangement.spacedBy(AzmnSpacing.sm),
        ) {
            item {
                AzmnField(value = label, onValueChange = { label = it }, label = stringResource(R.string.address_label_hint))
            }
            item {
                AzmnField(
                    value = recipient,
                    onValueChange = { recipient = it },
                    label = stringResource(R.string.recipient_hint),
                    isError = tried && recipient.trim().isEmpty(),
                    supporting = if (tried && recipient.trim().isEmpty()) stringResource(R.string.field_required) else null,
                )
            }
            item {
                AzmnField(
                    value = phone,
                    onValueChange = { phone = azmnLatinDigits(it) },
                    label = stringResource(R.string.phone_only_hint),
                    keyboardType = KeyboardType.Phone,
                    isError = tried && !phoneOk,
                    supporting = if (tried && !phoneOk) stringResource(R.string.invalid_phone) else null,
                )
            }
            item {
                AzmnSectionHeader(title = stringResource(R.string.governorate))
                if (provinces.isEmpty()) {
                    AzmnLoading()
                } else {
                    provinces.forEach { province ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = AzmnSpacing.xxs)
                                .clip(RoundedCornerShape(AzmnRadii.small))
                                .background(if (province.id == provinceId) AzmnColors.primaryLight else AzmnColors.surface)
                                .clickable { provinceId = province.id }
                                .padding(AzmnSpacing.sm),
                        ) {
                            Text(eg.edmn.azmn.core.design.AzmnLocale.pick(province.nameAr, province.nameEn), style = AzmnType.body.toTextStyle(), color = AzmnColors.textPrimary)
                        }
                    }
                    if (tried && provinceId == null) {
                        Text(stringResource(R.string.field_required), style = AzmnType.caption.toTextStyle(), color = AzmnColors.error)
                    }
                }
            }
            item {
                AzmnField(
                    value = city,
                    onValueChange = { city = it },
                    label = stringResource(R.string.city_hint),
                    isError = tried && city.trim().isEmpty(),
                    supporting = if (tried && city.trim().isEmpty()) stringResource(R.string.field_required) else null,
                )
            }
            item { AzmnField(value = district, onValueChange = { district = it }, label = stringResource(R.string.district_hint)) }
            item {
                AzmnField(
                    value = street,
                    onValueChange = { street = it },
                    label = stringResource(R.string.street_hint),
                    isError = tried && !streetOk,
                    supporting = if (tried && !streetOk) stringResource(R.string.field_required) else null,
                )
            }
            item { AzmnField(value = building, onValueChange = { building = it }, label = stringResource(R.string.building_hint)) }
            item { AzmnField(value = floor, onValueChange = { floor = it }, label = stringResource(R.string.floor_hint)) }
            item { AzmnField(value = apartment, onValueChange = { apartment = it }, label = stringResource(R.string.apartment_hint)) }
            item { AzmnField(value = landmark, onValueChange = { landmark = it }, label = stringResource(R.string.landmark_hint)) }
            item {
                AzmnCheckboxRow(
                    checked = isDefault,
                    onCheckedChange = { isDefault = it },
                    label = stringResource(R.string.default_address),
                )
            }
            if (failure != null) {
                item {
                    Text(
                        text = stringResource(errorText(failure)),
                        style = AzmnType.secondary.toTextStyle(),
                        color = AzmnColors.error,
                    )
                }
            }
            item {
                AzmnPrimaryButton(label = stringResource(R.string.save), loading = saving) {
                    tried = true
                    val chosen = provinceId
                    if (recipient.trim().isEmpty() || !phoneOk || city.trim().isEmpty() || !streetOk || chosen == null) return@AzmnPrimaryButton
                    scope.launch {
                        saving = true
                        failure = null
                        try {
                            state.api.createAddress(
                                CreateAddressRequest(
                                    recipientName = recipient.trim(),
                                    phone = phone.trim(),
                                    governorateId = chosen,
                                    city = city.trim(),
                                    street = street.trim(),
                                    label = label.trim().ifBlank { null },
                                    district = district.trim().ifBlank { null },
                                    building = building.trim(),
                                    floor = floor.trim().ifBlank { null },
                                    apartment = apartment.trim().ifBlank { null },
                                    landmark = landmark.trim().ifBlank { null },
                                    isDefault = isDefault,
                                ),
                                saveIntent.key,
                            )
                            saveIntent.onSuccess()
                            // The create call answers with no id, so the saved address is found in the list the server
                            // returns and handed to checkout; a failed lookup still closes the form.
                            val saved = runCatching { state.api.addresses().items }.getOrNull().orEmpty()
                                .firstOrNull { it.street.trim() == street.trim() && CheckoutRules.samePhone(it.phone, phone) && it.governorateId == chosen }
                            AddressHandoff.createdId = saved?.id
                            nav.pop()
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (refused: AuthFailure) {
                            saveIntent.onFailure(refused.code)
                            failure = refused.code ?: "network"
                        } catch (_: Exception) {
                            saveIntent.onFailure("network")
                            failure = "network"
                        } finally {
                            saving = false
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(AzmnSpacing.xl)) }
        }
    }
}
