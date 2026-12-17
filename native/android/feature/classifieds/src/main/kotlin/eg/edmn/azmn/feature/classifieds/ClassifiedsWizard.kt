package eg.edmn.azmn.feature.classifieds

import eg.edmn.azmn.core.design.azmnLatinDigits

/**
 * The new-ad wizard: section, specs, photos, price and place, review. Pure state and pure rules, so the five steps can
 * be tested without a screen; the screen only draws [ClassifiedDraft] and asks [validate] before moving on.
 *
 * The rules are the Flutter wizard's rules, unchanged: a title of at least three characters, a description of at least
 * thirty, three photos at least (twenty at most), a price that parses, a governorate and an area of at least two
 * characters. Publishing is free and nothing here takes money.
 */
enum class WizardStep { Section, Specs, Photos, Price, Review }

/** Why a step cannot move on. The screen turns each one into a string; no copy lives in this file. */
enum class WizardProblem {
    PickSection,
    PickCategory,
    Required,
    DescriptionTooShort,
    SpecsInvalid,
    InvalidNumber,
    PhotosCount,
    GovernoratePick,
}

data class ClassifiedDraft(
    val section: ClassifiedSection? = null,
    val category: String? = null,
    val title: String = "",
    val description: String = "",
    // Vehicles.
    val brand: String? = null,
    val model: String = "",
    val year: String = "",
    val mileage: String = "",
    val transmission: String? = null,
    val fuel: String? = null,
    val condition: String? = null,
    val engineCc: String = "",
    val color: String = "",
    val owners: String = "",
    val license: String = "",
    // Real estate.
    val listingKind: String? = null,
    val propertyType: String? = null,
    val areaSqm: String = "",
    val rooms: String = "",
    val bathrooms: String = "",
    val floor: String = "",
    val finishing: String? = null,
    val furnished: String? = null,
    val paymentMethod: String? = null,
    val downPayment: String = "",
    val compound: String = "",
    // Price and place.
    val price: String = "",
    val negotiable: Boolean = false,
    val governorateId: Int? = null,
    val area: String = "",
) {
    val isVehicles: Boolean get() = section?.isVehicles == true

    /** The down payment only exists when the seller chose instalments; otherwise it is not sent at all. */
    val downPaymentPiasters: Int?
        get() = if (paymentMethod == "INSTALLMENT") ClassifiedMoney.parseEgp(downPayment) else null

    val pricePiasters: Int? get() = ClassifiedMoney.parseEgp(price)

    /**
     * The same gate the Flutter wizard applies at each step. [photoCount] is passed in because the picked images belong
     * to the screen (they are bytes, not form values), and the wizard only needs how many there are.
     */
    fun validate(step: WizardStep, photoCount: Int): WizardProblem? = when (step) {
        WizardStep.Section -> when {
            section == null -> WizardProblem.PickSection
            category == null -> WizardProblem.PickCategory
            else -> null
        }

        WizardStep.Specs -> validateSpecs()

        WizardStep.Photos -> if (photoCount < MIN_PHOTOS) WizardProblem.PhotosCount else null

        WizardStep.Price -> when {
            pricePiasters == null -> WizardProblem.InvalidNumber
            governorateId == null -> WizardProblem.GovernoratePick
            area.trim().length < 2 -> WizardProblem.Required
            else -> null
        }

        WizardStep.Review -> null
    }

    private fun validateSpecs(): WizardProblem? {
        if (title.trim().length < 3) return WizardProblem.Required
        if (description.trim().length < MIN_DESCRIPTION) return WizardProblem.DescriptionTooShort
        if (isVehicles) {
            if (brand == null || model.trim().isEmpty()) return WizardProblem.SpecsInvalid
            if (readOrNull(year) == null || readOrNull(mileage) == null) return WizardProblem.InvalidNumber
            if (transmission == null || fuel == null || condition == null) return WizardProblem.SpecsInvalid
            if (engineCc.trim().isNotEmpty() && readOrNull(engineCc) == null) return WizardProblem.InvalidNumber
            if (owners.trim().isNotEmpty() && readOrNull(owners) == null) return WizardProblem.InvalidNumber
            if (license.trim().isNotEmpty() && !LICENSE.matches(license.trim())) return WizardProblem.InvalidNumber
            return null
        }
        if (listingKind == null || propertyType == null || finishing == null || furnished == null || paymentMethod == null) {
            return WizardProblem.SpecsInvalid
        }
        if (readOrNull(areaSqm) == null) return WizardProblem.InvalidNumber
        // Every optional number the payload sends is checked here too, so [read] never meets text it cannot read. The floor
        // is a free text field (a basement is negative: the server takes -3..60, `src/domain/classifieds.ts:169`), and a
        // word such as "ground" must be refused on this step, not reach the serializer.
        for (optional in listOf(rooms, bathrooms, floor)) {
            if (optional.trim().isNotEmpty() && readOrNull(optional) == null) return WizardProblem.InvalidNumber
        }
        if (propertyType in ClassifiedOptions.residential) {
            if (readOrNull(rooms) == null || readOrNull(bathrooms) == null) return WizardProblem.SpecsInvalid
        }
        if (paymentMethod == "INSTALLMENT" && ClassifiedMoney.parseEgp(downPayment) == null) return WizardProblem.SpecsInvalid
        return null
    }

    /**
     * The `specs` field the server parses. Only the keys that have a value are present, exactly as the Flutter wizard
     * builds it: an absent key means "the advertiser did not say", and a null would be rejected.
     */
    fun specsJson(): String {
        val fields = LinkedHashMap<String, String>()
        if (isVehicles) {
            fields["brand"] = quote(brand.orEmpty())
            fields["model"] = quote(model.trim())
            fields["year"] = number(read(year))
            fields["mileageKm"] = number(read(mileage))
            fields["transmission"] = quote(transmission.orEmpty())
            fields["fuel"] = quote(fuel.orEmpty())
            fields["condition"] = quote(condition.orEmpty())
            if (engineCc.trim().isNotEmpty()) fields["engineCc"] = number(read(engineCc))
            if (color.trim().isNotEmpty()) fields["color"] = quote(color.trim())
            if (owners.trim().isNotEmpty()) fields["ownersCount"] = number(read(owners))
            if (license.trim().isNotEmpty()) fields["licenseValidUntil"] = quote(license.trim())
        } else {
            fields["listingKind"] = quote(listingKind.orEmpty())
            fields["propertyType"] = quote(propertyType.orEmpty())
            fields["areaSqm"] = number(read(areaSqm))
            if (rooms.trim().isNotEmpty()) fields["rooms"] = number(read(rooms))
            if (bathrooms.trim().isNotEmpty()) fields["bathrooms"] = number(read(bathrooms))
            if (floor.trim().isNotEmpty()) fields["floor"] = number(read(floor))
            fields["finishing"] = quote(finishing.orEmpty())
            fields["furnished"] = quote(furnished.orEmpty())
            fields["paymentMethod"] = quote(paymentMethod.orEmpty())
            downPaymentPiasters?.let { fields["downPaymentPiasters"] = it.toString() }
            if (compound.trim().isNotEmpty()) fields["compound"] = quote(compound.trim())
        }
        return fields.entries.joinToString(prefix = "{", postfix = "}", separator = ",") { (key, value) ->
            "${quote(key)}:$value"
        }
    }

    companion object {
        const val MIN_PHOTOS = 3
        const val MAX_PHOTOS = 20
        const val MIN_DESCRIPTION = 30

        /** A plate that is valid until a month, as the server validates it: 2019-05. */
        val LICENSE = Regex("^\\d{4}-(0[1-9]|1[0-2])$")

        /**
         * The one way this wizard reads a number the advertiser typed: Arabic-Indic and Persian digits first, exactly the
         * conversion the check uses, so a value that passes the check is the value that is sent. Null when the text is not
         * a whole number.
         */
        private fun readOrNull(value: String): Int? = azmnLatinDigits(value).trim().toIntOrNull()

        /**
         * A number the wizard has already accepted in [validateSpecs]. The check above refuses anything [readOrNull] cannot
         * read, so this cannot fail; if the two ever drift it stops instead of sending a 0 the advertiser never typed.
         */
        private fun read(value: String): Int =
            readOrNull(value) ?: error("validated in validateSpecs(): $value")

        private fun number(value: Int): String = value.toString()

        /** JSON string escaping, so a model name or a compound with a quote in it cannot break the payload. */
        fun quote(value: String): String {
            val out = StringBuilder(value.length + 2)
            out.append('"')
            for (ch in value) {
                when (ch) {
                    '"' -> out.append("\\\"")
                    '\\' -> out.append("\\\\")
                    '\n' -> out.append("\\n")
                    '\r' -> out.append("\\r")
                    '\t' -> out.append("\\t")
                    else -> if (ch.code < 0x20) out.append("\\u").append(ch.code.toString(16).padStart(4, '0')) else out.append(ch)
                }
            }
            out.append('"')
            return out.toString()
        }
    }
}
