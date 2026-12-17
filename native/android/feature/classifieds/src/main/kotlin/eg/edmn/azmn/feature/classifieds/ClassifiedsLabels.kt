package eg.edmn.azmn.feature.classifieds

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import eg.edmn.azmn.core.strings.R

/**
 * The server's vocabulary rendered in the user's language. Every value that crosses the wire is spelled in
 * [ClassifiedOptions]; these functions are the only place that turns one into words, so the filter sheet, the wizard and
 * the listing screen can never disagree about what "SEMI_FINISHED" is called.
 */

/**
 * A brand the server adds later keeps its own value on screen instead of reading "other": the same rule the store's
 * statuses follow, where an unknown code is shown as it came rather than replaced by a label nobody wrote.
 */
@Composable
fun brandLabel(value: String): String = when (value) {
    "toyota" -> stringResource(R.string.brand_toyota)
    "hyundai" -> stringResource(R.string.brand_hyundai)
    "kia" -> stringResource(R.string.brand_kia)
    "chevrolet" -> stringResource(R.string.brand_chevrolet)
    "nissan" -> stringResource(R.string.brand_nissan)
    "bmw" -> stringResource(R.string.brand_bmw)
    "mercedes" -> stringResource(R.string.brand_mercedes)
    "fiat" -> stringResource(R.string.brand_fiat)
    "renault" -> stringResource(R.string.brand_renault)
    "skoda" -> stringResource(R.string.brand_skoda)
    "mg" -> stringResource(R.string.brand_mg)
    "chery" -> stringResource(R.string.brand_chery)
    else -> value.ifBlank { stringResource(R.string.brand_other) }
}

/**
 * The server accepts any text for `transmission`, so a value this build does not know keeps its own words on screen
 * instead of reading "automatic": a car that is not automatic would otherwise be described wrongly.
 */
@Composable
fun transmissionLabel(value: String): String = when (value) {
    "MANUAL" -> stringResource(R.string.transmission_manual)
    "AUTOMATIC" -> stringResource(R.string.transmission_automatic)
    else -> value.ifBlank { stringResource(R.string.transmission_automatic) }
}

@Composable
fun fuelLabel(value: String): String = when (value) {
    "DIESEL" -> stringResource(R.string.fuel_diesel)
    "GAS" -> stringResource(R.string.fuel_gas)
    "ELECTRIC" -> stringResource(R.string.fuel_electric)
    "HYBRID" -> stringResource(R.string.fuel_hybrid)
    else -> stringResource(R.string.fuel_petrol)
}

@Composable
fun conditionLabel(value: String): String = when (value) {
    "USED" -> stringResource(R.string.condition_used)
    else -> stringResource(R.string.condition_zero)
}

@Composable
fun finishingLabel(value: String): String = when (value) {
    "BRICK" -> stringResource(R.string.finishing_brick)
    "SEMI_FINISHED" -> stringResource(R.string.finishing_semi_finished)
    "FULLY_FINISHED" -> stringResource(R.string.finishing_fully_finished)
    else -> stringResource(R.string.finishing_super_lux)
}

@Composable
fun propertyLabel(value: String): String = when (value) {
    "VILLA" -> stringResource(R.string.property_villa)
    "TOWNHOUSE" -> stringResource(R.string.property_townhouse)
    "SHOP" -> stringResource(R.string.property_shop)
    "OFFICE" -> stringResource(R.string.property_office)
    "CLINIC" -> stringResource(R.string.property_clinic)
    "LAND" -> stringResource(R.string.property_land)
    "CHALET" -> stringResource(R.string.property_chalet)
    "OTHER" -> stringResource(R.string.property_other)
    else -> stringResource(R.string.property_apartment)
}

@Composable
fun listingKindLabel(value: String): String = when (value) {
    "RENT" -> stringResource(R.string.listing_kind_rent)
    else -> stringResource(R.string.listing_kind_sale)
}

@Composable
fun furnishedLabel(value: String): String = when (value) {
    "YES" -> stringResource(R.string.furnished_yes)
    else -> stringResource(R.string.furnished_no)
}

@Composable
fun paymentLabel(value: String): String = when (value) {
    "INSTALLMENT" -> stringResource(R.string.payment_installment)
    else -> stringResource(R.string.payment_cash)
}

/** The wizard's problem codes as sentences. A code the screen does not know shows the generic required hint. */
@Composable
fun problemText(problem: WizardProblem): String = when (problem) {
    WizardProblem.PickSection -> stringResource(R.string.classifieds_pick_section)
    WizardProblem.PickCategory -> stringResource(R.string.classifieds_pick_category)
    WizardProblem.Required -> stringResource(R.string.classifieds_required)
    WizardProblem.DescriptionTooShort -> stringResource(R.string.classifieds_description_too_short)
    WizardProblem.SpecsInvalid -> stringResource(R.string.classifieds_specs_invalid)
    WizardProblem.InvalidNumber -> stringResource(R.string.classifieds_invalid_number)
    WizardProblem.PhotosCount -> stringResource(R.string.classifieds_photos_hint)
    WizardProblem.GovernoratePick -> stringResource(R.string.classifieds_governorate_pick)
}
